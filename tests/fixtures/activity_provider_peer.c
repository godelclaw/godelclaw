/* activity_provider_peer ROOT DELAY-SECONDS
 *
 * A Chat Completions fixture that answers each connection in a process of its
 * own, so a delayed reply holds up no other call. A request's prompt is its
 * last message's content: "dropped-response" loses its connection unanswered,
 * a prompt beginning "slow" waits DELAY-SECONDS, any other waits 0.1 s; each
 * answer is "answer:" and the prompt. Every request is recorded in ROOT/calls
 * as "MONOTONIC-NS<TAB>PROMPT"; the listening port is written to ROOT/port. */
#define _POSIX_C_SOURCE 200809L
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

static const char *root;
static double delay_seconds;

static void put_file(const char *name, const char *text) {
    char path[4096], temporary[4200];
    snprintf(path, sizeof(path), "%s/%s", root, name);
    snprintf(temporary, sizeof(temporary), "%s.partial", path);
    FILE *out = fopen(temporary, "w");
    if (!out) { perror("port file"); exit(3); }
    fputs(text, out); fclose(out);
    if (rename(temporary, path)) { perror("port file"); exit(3); }
}
static void pause_for(double seconds) {
    struct timespec wait = {.tv_sec = (time_t)seconds, .tv_nsec = (long)((seconds - (double)(time_t)seconds) * 1e9)};
    while (nanosleep(&wait, &wait) && errno == EINTR) {}
}
/* The JSON string value after the last occurrence of KEY, raw (escapes kept)
 * and decoded for comparison; empty when absent. */
static void string_after(const char *body, const char *key, char *raw, size_t raw_size, char *plain, size_t plain_size) {
    raw[0] = plain[0] = 0;
    const char *found = NULL, *at = body;
    while ((at = strstr(at, key))) { found = at; at += strlen(key); }
    if (!found) return;
    const char *p = found + strlen(key);
    while (*p == ' ' || *p == ':') ++p;
    if (*p != '"') return;
    ++p;
    size_t r = 0, d = 0;
    while (*p && *p != '"' && r + 2 < raw_size && d + 1 < plain_size) {
        if (*p == '\\' && p[1]) {
            raw[r++] = p[0]; raw[r++] = p[1];
            plain[d++] = p[1] == 'n' ? '\n' : p[1];
            p += 2;
        } else { raw[r++] = *p; plain[d++] = *p; ++p; }
    }
    raw[r] = plain[d] = 0;
}
static void answer(int client) {
    static char request[1 << 20];
    size_t used = 0; char *end = NULL;
    while (used + 1 < sizeof(request)) {
        ssize_t n = recv(client, request + used, sizeof(request) - 1 - used, 0);
        if (n <= 0) return;
        used += (size_t)n; request[used] = 0;
        if ((end = strstr(request, "\r\n\r\n"))) break;
    }
    if (!end) return;
    size_t header = (size_t)(end + 4 - request), length = 0;
    for (const char *line = request; line && line < end; line = strstr(line, "\r\n") ? strstr(line, "\r\n") + 2 : NULL)
        if (strncasecmp(line, "Content-Length:", 15) == 0) { length = strtoul(line + 15, NULL, 10); break; }
    while (used < header + length && used + 1 < sizeof(request)) {
        ssize_t n = recv(client, request + used, sizeof(request) - 1 - used, 0);
        if (n <= 0) return;
        used += (size_t)n; request[used] = 0;
    }
    const char *body = request + header;
    char prompt_raw[65536], prompt[65536], model_raw[1024], model[1024];
    string_after(body, "\"content\"", prompt_raw, sizeof(prompt_raw), prompt, sizeof(prompt));
    string_after(body, "\"model\"", model_raw, sizeof(model_raw), model, sizeof(model));
    struct timespec now; clock_gettime(CLOCK_MONOTONIC, &now);
    char line[66000];
    int size = snprintf(line, sizeof(line), "%lld\t%s\n", (long long)now.tv_sec * 1000000000LL + now.tv_nsec, prompt);
    char path[4096]; snprintf(path, sizeof(path), "%s/calls", root);
    int calls = open(path, O_WRONLY | O_CREAT | O_APPEND, 0600);
    if (calls >= 0) { if (write(calls, line, (size_t)size) < 0) perror("calls"); close(calls); }
    if (strcmp(prompt, "dropped-response") == 0) { shutdown(client, SHUT_RDWR); return; }
    pause_for(strncmp(prompt, "slow", 4) == 0 ? delay_seconds : 0.1);
    static char reply[140000];
    int n = snprintf(reply, sizeof(reply),
        "{\"id\":\"fixture\",\"model\":\"%s\",\"choices\":[{\"index\":0,\"message\":{\"role\":\"assistant\",\"content\":\"answer:%s\"},"
        "\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":3,\"completion_tokens\":4,\"total_tokens\":7}}", model_raw, prompt_raw);
    char head[256];
    int h = snprintf(head, sizeof(head), "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n", n);
    if (send(client, head, (size_t)h, MSG_NOSIGNAL) == h) send(client, reply, (size_t)n, MSG_NOSIGNAL);
}

int main(int argc, char **argv) {
    if (argc != 3) { fputs("usage: activity_provider_peer ROOT DELAY-SECONDS\n", stderr); return 2; }
    root = argv[1]; delay_seconds = strtod(argv[2], NULL);
    signal(SIGCHLD, SIG_IGN);
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    int yes = 1; setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
    struct sockaddr_in address = {.sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    socklen_t size = sizeof(address);
    if (bind(listener, (struct sockaddr *)&address, size) || listen(listener, 64) ||
        getsockname(listener, (struct sockaddr *)&address, &size)) { perror("listen"); return 3; }
    char port[16]; snprintf(port, sizeof(port), "%u", ntohs(address.sin_port)); put_file("port", port);
    for (;;) {
        int client = accept(listener, NULL, NULL);
        if (client < 0) { if (errno == EINTR) continue; perror("accept"); return 3; }
        pid_t child = fork();
        if (child == 0) { close(listener); answer(client); close(client); _exit(0); }
        close(client);
    }
}
