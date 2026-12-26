/* A Unix-socket relay to a store server that loses one reply after the
   server committed, for tests of lost replies.

   Usage: dropping_unix_relay LISTEN UPSTREAM EVENTS RELEASE SECONDS DROPS [MARK]
   DROPS is 0, 1 or close.

   Connections are taken one at a time and relayed frame by frame; a frame is
   an 8-byte header whose last four bytes are the big-endian size of its body.
   Each accepted connection appends "connection" to EVENTS. With DROPS 1, the
   reply to the first request that names LedgerCall is read and not
   forwarded: the relay appends "dropped" to EVENTS, waits until the file
   RELEASE exists, and closes the client's connection. Every other frame,
   and with DROPS 0 every frame, is forwarded as it is. With MARK, each
   request that contains it appends "marked" to EVENTS, so a test counts the
   calls of one verb. With DROPS close, every connection is closed as soon as
   it is accepted, forwarding nothing. The relay exits after SECONDS. */
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

#define MAX_BODY (64u * 1024u * 1024u)

static int full_read(int fd, unsigned char *buffer, size_t size) {
    size_t done = 0;
    while (done < size) {
        ssize_t got = read(fd, buffer + done, size - done);
        if (got < 0 && errno == EINTR) continue;
        if (got <= 0) return -1;
        done += (size_t)got;
    }
    return 0;
}

static int full_write(int fd, const unsigned char *buffer, size_t size) {
    size_t done = 0;
    while (done < size) {
        ssize_t put = write(fd, buffer + done, size - done);
        if (put < 0 && errno == EINTR) continue;
        if (put <= 0) return -1;
        done += (size_t)put;
    }
    return 0;
}

/* One frame of FD, header included, in *FRAME (allocated) and *SIZE; -1 at
   the end of the stream or on a fault. */
static int read_frame(int fd, unsigned char **frame, size_t *size) {
    unsigned char header[8];
    if (full_read(fd, header, sizeof header)) return -1;
    uint32_t body = ((uint32_t)header[4] << 24) | ((uint32_t)header[5] << 16) | ((uint32_t)header[6] << 8) | header[7];
    if (body > MAX_BODY) return -1;
    unsigned char *all = malloc(sizeof header + body);
    if (!all) return -1;
    memcpy(all, header, sizeof header);
    if (body && full_read(fd, all + sizeof header, body)) {
        free(all);
        return -1;
    }
    *frame = all;
    *size = sizeof header + body;
    return 0;
}

static void note(const char *path, const char *line) {
    FILE *file = fopen(path, "a");
    if (file) {
        fprintf(file, "%s\n", line);
        fclose(file);
    }
}

static int contains(const unsigned char *frame, size_t size, const char *marker) {
    size_t length = strlen(marker);
    for (size_t i = 0; length && i + length <= size; i++)
        if (!memcmp(frame + i, marker, length)) return 1;
    return 0;
}

static int address_of(const char *path, struct sockaddr_un *address) {
    memset(address, 0, sizeof *address);
    address->sun_family = AF_UNIX;
    if (strlen(path) >= sizeof address->sun_path) return -1;
    memcpy(address->sun_path, path, strlen(path) + 1);
    return 0;
}

static int connect_to(const char *path) {
    struct sockaddr_un address;
    if (address_of(path, &address)) return -1;
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return -1;
    if (connect(fd, (struct sockaddr *)&address, sizeof address)) {
        close(fd);
        return -1;
    }
    return fd;
}

static void wait_for(const char *path) {
    struct timespec pause = {0, 10 * 1000 * 1000};
    while (access(path, F_OK)) nanosleep(&pause, NULL);
}

int main(int argc, char **argv) {
    if ((argc != 7 && argc != 8) || (strcmp(argv[6], "0") && strcmp(argv[6], "1") && strcmp(argv[6], "close"))) {
        fprintf(stderr, "usage: %s LISTEN UPSTREAM EVENTS RELEASE SECONDS 0|1|close [MARK]\n", argv[0]);
        return 2;
    }
    const char *upstream = argv[2], *events = argv[3], *release = argv[4], *mark = argc == 8 ? argv[7] : "";
    signal(SIGPIPE, SIG_IGN);
    struct sockaddr_un address;
    if (address_of(argv[1], &address)) {
        fprintf(stderr, "socket path of %zu bytes is longer than a Unix socket holds\n", strlen(argv[1]));
        return 2;
    }
    int listener = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (listener < 0 || bind(listener, (struct sockaddr *)&address, sizeof address) || listen(listener, 8)) {
        perror("relay");
        return 2;
    }
    /* bind creates the socket before clients can connect. Publish the
       empty event log only when the listener is ready. */
    FILE *ready = fopen(events, "w");
    if (!ready || fclose(ready)) {
        perror("relay events");
        return 2;
    }
    alarm((unsigned)atoi(argv[5]));
    int dropped = strcmp(argv[6], "1") != 0, closing = !strcmp(argv[6], "close");
    for (;;) {
        int client = accept(listener, NULL, NULL);
        if (client < 0) {
            if (errno == EINTR) continue;
            break;
        }
        note(events, "connection");
        if (closing) {
            close(client);
            continue;
        }
        int server = connect_to(upstream);
        while (server >= 0) {
            unsigned char *request, *reply;
            size_t request_size, reply_size;
            if (read_frame(client, &request, &request_size)) break;
            int lose = !dropped && contains(request, request_size, "LedgerCall");
            if (*mark && contains(request, request_size, mark)) note(events, "marked");
            int failed = full_write(server, request, request_size);
            free(request);
            if (failed || read_frame(server, &reply, &reply_size)) break;
            if (lose) {
                free(reply);
                dropped = 1;
                note(events, "dropped");
                wait_for(release);
                break;
            }
            failed = full_write(client, reply, reply_size);
            free(reply);
            if (failed) break;
        }
        if (server >= 0) close(server);
        close(client);
    }
    return 0;
}
