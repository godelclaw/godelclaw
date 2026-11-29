/* A Unix-socket peer that accepts every connection and never answers, for
   tests of client deadlines.

   Usage: stalled_unix_peer SOCKET COUNT-FILE SECONDS

   Each accepted connection appends one line to COUNT-FILE and is held open
   unanswered; the peer exits after SECONDS. */
#include <errno.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

#define HELD 256

int main(int argc, char **argv) {
    if (argc != 4) {
        fprintf(stderr, "usage: %s SOCKET COUNT-FILE SECONDS\n", argv[0]);
        return 2;
    }
    struct sockaddr_un address;
    memset(&address, 0, sizeof address);
    address.sun_family = AF_UNIX;
    if (strlen(argv[1]) >= sizeof address.sun_path) {
        fprintf(stderr, "socket path of %zu bytes is longer than a Unix socket holds\n", strlen(argv[1]));
        return 2;
    }
    memcpy(address.sun_path, argv[1], strlen(argv[1]) + 1);
    int listener = socket(AF_UNIX, SOCK_STREAM, 0);
    if (listener < 0) {
        perror("socket");
        return 1;
    }
    unlink(argv[1]);
    if (bind(listener, (struct sockaddr *)&address, sizeof address) < 0 || listen(listener, 16) < 0) {
        perror(argv[1]);
        return 1;
    }
    int held[HELD];
    int count = 0;
    time_t end = time(NULL) + atoi(argv[3]);
    while (time(NULL) < end) {
        struct pollfd ready = {listener, POLLIN, 0};
        if (poll(&ready, 1, 100) > 0 && (ready.revents & POLLIN)) {
            int connection = accept(listener, NULL, NULL);
            if (connection < 0) {
                if (errno == EINTR) continue;
                perror("accept");
                break;
            }
            FILE *file = fopen(argv[2], "a");
            if (file) {
                fputs("connection\n", file);
                fclose(file);
            }
            if (count < HELD) held[count++] = connection;
            else close(connection);
        }
    }
    for (int i = 0; i < count; i++) close(held[i]);
    close(listener);
    unlink(argv[1]);
    return 0;
}
