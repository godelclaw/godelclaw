/* A scripted channel service that keeps a queue of tasks, for tests of a
 * client as a whole.
 *
 *   native_task_peer SOCKET DIRECTORY [MUTE]
 *
 * A file DIRECTORY/controls/ID or DIRECTORY/inputs/ID is a task that waits, its
 * contents the task's body. NEXT gives the controls and then the inputs, each by
 * name, NEXT_CONTROL only the controls. WAIT answers as soon as a task has come
 * after its token, else at its deadline. RESULT moves the task to
 * DIRECTORY/answered; while DIRECTORY/refuse holds a number above 0, it counts
 * one down and answers UNAVAILABLE instead. SUBMIT is stored. Each request is a
 * line of DIRECTORY/requests: the monotonic clock in milliseconds, CODE, ID and
 * body, with tabs between. MUTE is a stream socket that takes connections and
 * never says a word. All is ready once DIRECTORY/ready exists. */
#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

#define EPOCH "0123456789abcdef0123456789abcdef"
static const char *directory;

static void fail(const char *what) { perror(what); exit(2); }
static long now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000L + t.tv_nsec / 1000000L;
}
static const char *at(const char *folder, const char *name) {
    static char paths[2][4096];
    static int turn;
    char *path = paths[turn ^= 1];
    if (snprintf(path, 4096, "%s/%s%s%s", directory, folder, *name ? "/" : "", name) >= 4096) fail("path");
    return path;
}
static int listen_at(const char *name, int kind) {
    struct sockaddr_un address = {.sun_family = AF_UNIX};
    if (strlen(name) >= sizeof(address.sun_path)) { errno = ENAMETOOLONG; fail(name); }
    strcpy(address.sun_path, name);
    int fd = socket(AF_UNIX, kind, 0);
    unlink(name);
    if (fd < 0 || bind(fd, (struct sockaddr *)&address, sizeof(address)) || chmod(name, 0600) || listen(fd, 64)) fail(name);
    return fd;
}
/* The first name of the folder after `after`, and how many there are. */
static int names(const char *folder, const char *after, char first[65]) {
    int count = 0;
    first[0] = 0;
    DIR *entries = opendir(at(folder, ""));
    if (!entries) return 0;
    for (struct dirent *e; (e = readdir(entries));) {
        if (e->d_name[0] == '.' || strlen(e->d_name) > 64) continue;
        ++count;
        if (strcmp(e->d_name, after) > 0 && (!first[0] || strcmp(e->d_name, first) < 0)) strcpy(first, e->d_name);
    }
    closedir(entries);
    return count;
}
/* How many tasks have ever come. Each leaves a mark when it is first seen, so
 * that one on its way from folder to folder is counted neither twice nor not
 * at all. */
static void mark(const char *id) {
    int fd = open(at("came", id), O_CREAT | O_WRONLY, 0600);
    if (fd < 0 || close(fd)) fail("came");
}
static int ever_came(void) {
    static const char *folders[] = {"controls", "inputs"};
    char name[65];
    for (int i = 0; i < 2; ++i) for (names(folders[i], "", name); *name;) {
        char last[65];
        mark(strcpy(last, name));
        names(folders[i], last, name);
    }
    return names("came", "", name);
}
static size_t contents(const char *path, char *out, size_t size) {
    FILE *in = fopen(path, "r");
    if (!in) return 0;
    size_t n = fread(out, 1, size - 1, in);
    fclose(in);
    out[n] = 0;
    return n;
}
static int refused(void) {
    char text[32];
    int lock = open(at("refuse.lock", ""), O_CREAT | O_RDWR, 0600);
    if (lock < 0 || flock(lock, LOCK_EX)) fail("refuse.lock");
    long left = contents(at("refuse", ""), text, sizeof(text)) ? atol(text) : 0;
    if (left > 0) {
        FILE *out = fopen(at("refuse", ""), "w");
        if (!out || fprintf(out, "%ld", left - 1) < 0 || fclose(out)) fail("refuse");
    }
    close(lock);
    return left > 0;
}

static void serve(int peer) {
    static char packet[6 + 64 + 65536 + 1], id[65], name[65], body[65537], reply[6 + 64 + 65536];
    ssize_t n = recv(peer, packet, sizeof(packet) - 1, 0);
    if (n < 6 || memcmp(packet, "CWP1", 4) || packet[5] > 64 || 6 + packet[5] > n) return;
    int code = packet[4], length = packet[5], answer = 64;
    packet[n] = 0;
    memcpy(id, packet + 6, (size_t)length);
    char *text = packet + 6 + length, line[256];
    int log = open(at("requests", ""), O_CREAT | O_WRONLY | O_APPEND, 0600);
    int size = snprintf(line, sizeof(line), "%ld\t%d\t%s\t%.120s\n", now_ms(), code, id, text);
    if (log < 0 || write(log, line, (size_t)size) != size) fail("requests");
    close(log);
    if (code == 1 || code == 6) {
        const char *folder = "controls";
        int in_controls = !*id || !access(at("controls", id), F_OK);
        if (in_controls) names(folder, id, name);
        if (!*name && code == 1) names(folder = "inputs", in_controls ? "" : id, name);
        if (*name && contents(at(folder, name), body, sizeof(body))) answer = 65;
    } else if (code == 2) {
        if (refused()) answer = 71;
        else {
            /* Taken away once, and there with its answer whole. */
            char taken[4096];
            snprintf(taken, sizeof(taken), "%s/.taken-%s", directory, id);
            mark(id);
            answer = rename(at("controls", id), taken) && rename(at("inputs", id), taken) ? 68 : 66;
            FILE *out = answer == 66 ? fopen(taken, "w") : NULL;
            if (out && (fputs(text, out) < 0 || fclose(out) || rename(taken, at("answered", id)))) fail("answered");
        }
    } else if (code == 4) {
        answer = 66;
    } else if (code == 5) {
        char *dot = strchr(id, '.');
        long due = now_ms() + (dot ? atol(text) : 0);
        while (dot && ever_came() <= atoi(dot + 1) && now_ms() < due) usleep(5000);
        int came = ever_came();
        if (dot && came > atoi(dot + 1)) answer = 67;
        snprintf(name, sizeof(name), EPOCH ".%d", came);
    }
    size_t name_length = strlen(name), body_length = strlen(body);
    memcpy(reply, "CWP1", 4);
    reply[4] = (char)answer;
    reply[5] = (char)name_length;
    memcpy(reply + 6, name, name_length);
    memcpy(reply + 6 + name_length, body, body_length);
    if (send(peer, reply, 6 + name_length + body_length, MSG_NOSIGNAL) < 0 && errno != EPIPE) fail("send");
}

int main(int argc, char **argv) {
    if (argc != 3 && argc != 4) { fprintf(stderr, "usage: native_task_peer SOCKET DIRECTORY [MUTE]\n"); return 2; }
    directory = argv[2];
    const char *folders[] = {"controls", "inputs", "answered", "came"};
    for (int i = 0; i < 4; ++i) if (mkdir(at(folders[i], ""), 0700) && errno != EEXIST) fail(folders[i]);
    int listener = listen_at(argv[1], SOCK_SEQPACKET);
    if (argc == 4) listen_at(argv[3], SOCK_STREAM);
    signal(SIGCHLD, SIG_IGN);
    FILE *ready = fopen(at("ready", ""), "w");
    if (!ready || fclose(ready)) fail("ready");
    for (;;) {
        int peer = accept(listener, NULL, NULL);
        if (peer < 0) { if (errno == EINTR) continue; fail("accept"); }
        /* A client that waits holds nobody else up. */
        if (!fork()) { close(listener); serve(peer); _exit(0); }
        close(peer);
    }
}
