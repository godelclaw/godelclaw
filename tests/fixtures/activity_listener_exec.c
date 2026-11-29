/* activity_listener_exec SOCKET PROGRAM ARGUMENT...
 *
 * Binds a private SOCK_SEQPACKET listener at SOCKET (a fresh path), then
 * runs PROGRAM with its arguments, each "{fd}" replaced by the listener's
 * descriptor: for a coordinator that takes an inherited worker listener, as
 * CeTTa's durable activity service does. */
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc < 3) { fputs("usage: activity_listener_exec SOCKET PROGRAM ARGUMENT...\n", stderr); return 2; }
    struct sockaddr_un address = {.sun_family = AF_UNIX};
    if (strlen(argv[1]) >= sizeof(address.sun_path)) { fputs("socket path too long\n", stderr); return 2; }
    strcpy(address.sun_path, argv[1]);
    int listener = socket(AF_UNIX, SOCK_SEQPACKET, 0);
    if (listener < 0) { perror("socket"); return 3; }
    /* A coordinator restarted on the same path replaces the earlier socket. */
    struct stat existing;
    if (lstat(argv[1], &existing) == 0) {
        if (!S_ISSOCK(existing.st_mode)) { fputs("socket path names something else\n", stderr); return 3; }
        unlink(argv[1]);
    }
    if (bind(listener, (struct sockaddr *)&address, sizeof(address)) || chmod(argv[1], 0600) || listen(listener, 16)) {
        perror("listener"); return 3;
    }
    char descriptor[16];
    snprintf(descriptor, sizeof(descriptor), "%d", listener);
    for (int i = 3; i < argc; ++i)
        if (strcmp(argv[i], "{fd}") == 0) argv[i] = descriptor;
    execv(argv[2], argv + 2);
    perror("exec");
    return 127;
}
