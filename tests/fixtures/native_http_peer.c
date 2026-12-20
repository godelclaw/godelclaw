/* Loopback-only HTTP fixture. CeTTa owns orchestration and assertions. */
#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

static void fail(const char *what) { perror(what); exit(2); }
static FILE *file(const char *root, const char *name, const char *mode) {
    char path[4096];
    if (snprintf(path,sizeof(path),"%s/%s",root,name)>=(int)sizeof(path)) { errno=ENAMETOOLONG;fail("path"); }
    FILE *out=fopen(path,mode); if(!out)fail(path); return out;
}
/* A number a test polls is replaced whole: a reader never sees it empty. */
static void write_number(const char *root,const char *name,unsigned long value) {
    char temporary[256],from[4096],to[4096];
    if(snprintf(temporary,sizeof(temporary),"%s.tmp",name)>=(int)sizeof(temporary) ||
       snprintf(from,sizeof(from),"%s/%s",root,temporary)>=(int)sizeof(from) ||
       snprintf(to,sizeof(to),"%s/%s",root,name)>=(int)sizeof(to)){errno=ENAMETOOLONG;fail("path");}
    FILE *out=file(root,temporary,"w");fprintf(out,"%lu\n",value);if(fclose(out))fail("close");
    if(rename(from,to))fail("rename");
}
static char *read_file(const char *root,const char *name,size_t *length) {
    FILE *in=file(root,name,"rb");if(fseek(in,0,SEEK_END))fail("seek");long n=ftell(in);
    if(n<0 || n>16777216){errno=EFBIG;fail("fixture size");}
    rewind(in);
    char *data=malloc((size_t)n+1);if(!data)fail("malloc");
    if(fread(data,1,(size_t)n,in)!=(size_t)n)fail("read");
    fclose(in);data[n]=0;*length=(size_t)n;return data;
}
static int send_all(int fd,const char *data,size_t length) {
    while(length){ssize_t n=send(fd,data,length,MSG_NOSIGNAL);if(n<0){if(errno==EINTR)continue;return 0;}if(n==0)return 0;data+=n;length-=(size_t)n;}return 1;
}

/* Telegram's fixture replies follow the method and the caller's offset. */
static int notice_method(const char *request,const char *method) {
    if(strncmp(request,"POST ",5))return 0;
    const char *path=request+5,*end=strchr(path,' ');
    const size_t length=strlen(method);
    if(!end || (size_t)(end-path)<=length)return 0;
    const char *suffix=end-length;
    return suffix[-1]=='/' && !memcmp(suffix,method,length);
}
static void notice_record(const char *root,const char *kind,unsigned long sequence,
                          const char *body,size_t length) {
    char name[64];
    snprintf(name,sizeof(name),"notice-%s-%lu.body",kind,sequence);
    FILE *out=file(root,name,"wb");
    if(fwrite(body,1,length,out)!=length || fclose(out))fail("notice record");
    snprintf(name,sizeof(name),"notice-%s-count",kind);
    write_number(root,name,sequence);
}
static void notice_reply(const char *root,const char *request,size_t header,size_t length,
                         unsigned long *sends,unsigned long *deletes,char reply[64]) {
    const char *body=request+header;
    if(notice_method(request,"getUpdates")){
        const char *offset=strstr(body,"\"offset\"");
        const char *separator=offset?strchr(offset,':'):NULL;
        if(!separator){errno=EINVAL;fail("notice offset");}
        char *end=NULL;
        errno=0;
        unsigned long value=strtoul(separator+1,&end,10);
        if(errno || end==separator+1){errno=EINVAL;fail("notice offset");}
        size_t size=0;
        char *setting=read_file(root,"notice-phase",&size);
        long phase=strtol(setting,NULL,10);
        free(setting);
        if(phase<1 || phase>2){errno=EINVAL;fail("notice phase");}
        snprintf(reply,64,"notice-%ld-updates-%lu.body",phase,value>3?4ul:value);
    }else if(notice_method(request,"sendMessage")){
        notice_record(root,"send",++*sends,body,length);
        snprintf(reply,64,"notice-delivered.body");
    }else if(notice_method(request,"deleteMessage")){
        notice_record(root,"delete",++*deletes,body,length);
    }
}
static void write_stamp(const char *root, unsigned long request, const char *phase) {
    struct timespec now;
    char name[64];
    if (clock_gettime(CLOCK_MONOTONIC, &now)) fail("clock");
    snprintf(name, sizeof(name), "request-%lu.%s-ns", request, phase);
    write_number(root, name, (unsigned long)now.tv_sec * 1000000000ul + (unsigned long)now.tv_nsec);
}
static int measure(int argc,char **argv) {
    if(argc<5 || strcmp(argv[3],"--")){fprintf(stderr,"--measure REPORT -- PROGRAM ARGS...\n");return 2;}
    struct timespec start,end;
    if(clock_gettime(CLOCK_MONOTONIC,&start))fail("clock");
    pid_t child=fork();if(child<0)fail("fork");
    if(child==0){execvp(argv[4],argv+4);perror("exec");_exit(127);}
    int status;struct rusage usage;
    while(wait4(child,&status,0,&usage)<0){if(errno!=EINTR)fail("wait4");}
    if(clock_gettime(CLOCK_MONOTONIC,&end))fail("clock");
    long long elapsed=(long long)(end.tv_sec-start.tv_sec)*1000000000LL+end.tv_nsec-start.tv_nsec;
    int code=WIFEXITED(status)?WEXITSTATUS(status):128+WTERMSIG(status);
    FILE *report=fopen(argv[2],"w");if(!report)fail("measurement report");
    fprintf(report,"{\"elapsed_ns\":%lld,\"peak_rss_kib\":%ld,\"exit\":%d}\n",elapsed,usage.ru_maxrss,code);
    if(fclose(report))fail("measurement close");
    return code;
}
int main(int argc,char **argv) {
    if(argc>1 && !strcmp(argv[1],"--measure"))return measure(argc,argv);
    if(argc>1 && !strcmp(argv[1],"--user")) {
        if(argc>=3 && !strcmp(argv[2],"is-active")){puts("active");return 0;}
        return 1;
    }
    int notices=argc==3 && !strcmp(argv[2],"--telegram-notices");
    if(argc!=2 && !notices){fprintf(stderr,"native-http-peer PRIVATE_DIRECTORY [--telegram-notices]\n");return 2;}
    signal(SIGPIPE,SIG_IGN);const char *root=argv[1];
    const char *trace = getenv("CETTA_HTTP_PEER_TIMESTAMPS");
    int timestamps = trace && !strcmp(trace, "1");
    int server=socket(AF_INET,SOCK_STREAM,0);if(server<0)fail("socket");
    struct sockaddr_in address={.sin_family=AF_INET,.sin_addr.s_addr=htonl(INADDR_LOOPBACK),.sin_port=0};
    if(bind(server,(struct sockaddr *)&address,sizeof(address))||listen(server,16))fail("listen");
    socklen_t width=sizeof(address);if(getsockname(server,(struct sockaddr *)&address,&width))fail("getsockname");
    unsigned long sends=0,deletes=0;
    if(notices){write_number(root,"notice-send-count",0);write_number(root,"notice-delete-count",0);}
    write_number(root,"count",0);write_number(root,"port",ntohs(address.sin_port));
    for(unsigned long count=1;;count++) {
        int client=accept(server,NULL,NULL);if(client<0){if(errno==EINTR)continue;fail("accept");}
        struct timeval timeout={.tv_sec=10};setsockopt(client,SOL_SOCKET,SO_RCVTIMEO,&timeout,sizeof(timeout));
        size_t used=0,capacity=16777216u+65536u;char *request=malloc(capacity+1);if(!request)fail("malloc");
        char *boundary=NULL;
        while(!boundary && used<65536u){ssize_t n=recv(client,request+used,65536u-used,0);if(n<=0)break;used+=(size_t)n;request[used]=0;boundary=strstr(request,"\r\n\r\n");}
        if(!boundary){free(request);close(client);count--;continue;}
        size_t header=(size_t)(boundary-request)+4u,length=0;
        for(char *row=request;row<boundary;){char *end=strstr(row,"\r\n");if(!end)break;
            if(!strncasecmp(row,"Content-Length:",15))length=(size_t)strtoull(row+15,NULL,10);
            row=end+2;}
        if(length>16777216u){free(request);close(client);count--;continue;}
        while(used<header+length){ssize_t n=recv(client,request+used,header+length-used,0);if(n<=0)break;used+=(size_t)n;}
        if(used!=header+length){free(request);close(client);count--;continue;}
        if(timestamps) write_stamp(root,count,"started");
        char name[64];snprintf(name,sizeof(name),"request-%lu.headers",count);FILE *out=file(root,name,"wb");fwrite(request,1,header,out);fclose(out);
        snprintf(name,sizeof(name),"request-%lu.body",count);out=file(root,name,"wb");fwrite(request+header,1,length,out);fclose(out);
        char routed_reply[64]="";
        if(notices){request[used]=0;notice_reply(root,request,header,length,&sends,&deletes,routed_reply);}
        free(request);write_number(root,"count",count);
        /* An optional first-response barrier lets the native controller
         * exercise lifecycle changes while an inference is outstanding. */
        if(count==1){
            char hold[4096],release[4096];
            if(snprintf(hold,sizeof(hold),"%s/hold-first-response",root)>=(int)sizeof(hold) ||
               snprintf(release,sizeof(release),"%s/release-1",root)>=(int)sizeof(release)) fail("barrier path");
            if(!access(hold,F_OK)) while(access(release,F_OK)!=0){
                struct timespec pause={.tv_nsec=10000000L};
                while(nanosleep(&pause,&pause)&&errno==EINTR){}
            }
        }
        /* An optional before-N.sh runs with /bin/sh in ROOT, and finishes,
         * before request N's reply is chosen: a test acts while that request
         * waits, as it would with a hook in its own server. */
        snprintf(name,sizeof(name),"before-%lu.sh",count);
        char hook[4096];snprintf(hook,sizeof(hook),"%s/%s",root,name);
        if(!access(hook,R_OK)){
            pid_t child=fork();
            if(child==0){if(chdir(root)!=0)_exit(126);execl("/bin/sh","sh",hook,(char*)NULL);_exit(127);}
            if(child>0){int status_code;while(waitpid(child,&status_code,0)<0&&errno==EINTR){}}
        }
        size_t n=0;char *setting=read_file(root,"delay-ms",&n);long delay=strtol(setting,NULL,10);free(setting);
        if(delay>0){struct timespec pause={.tv_sec=delay/1000,.tv_nsec=(delay%1000)*1000000L};while(nanosleep(&pause,&pause)&&errno==EINTR){}}
        /* A scripted status for this request number takes precedence. */
        snprintf(name,sizeof(name),"status-%lu",count);
        char scripted_status[4096];snprintf(scripted_status,sizeof(scripted_status),"%s/%s",root,name);
        setting=read_file(root,access(scripted_status,R_OK)==0?name:"status",&n);int status=(int)strtol(setting,NULL,10);free(setting);
        if(status==0){close(client);continue;}
        /* A scripted reply for this request number takes precedence. */
        snprintf(name,sizeof(name),"response-%lu.body",count);
        char scripted[4096];snprintf(scripted,sizeof(scripted),"%s/%s",root,name);
        const char *fallback=routed_reply[0]?routed_reply:"response.body";
        char *body=read_file(root,access(scripted,R_OK)==0?name:fallback,&n);char response[4352];
        /* An optional retry-after file adds its value as a Retry-After header. */
        char retry_path[4096];long retry=-1;
        if(snprintf(retry_path,sizeof(retry_path),"%s/retry-after",root)>=(int)sizeof(retry_path)) fail("retry path");
        if(!access(retry_path,R_OK)){size_t size=0;char *value=read_file(root,"retry-after",&size);retry=strtol(value,NULL,10);free(value);}
        char retry_header[64]="";
        if(retry>=0) snprintf(retry_header,sizeof(retry_header),"Retry-After: %ld\r\n",retry);
        /* An optional response-headers file adds its lines, each ending in CRLF, as they stand. */
        char extra_path[4096],extra[4096]="";
        if(snprintf(extra_path,sizeof(extra_path),"%s/response-headers",root)>=(int)sizeof(extra_path)) fail("headers path");
        if(!access(extra_path,R_OK)){size_t size=0;char *lines=read_file(root,"response-headers",&size);if(size>=sizeof(extra)) fail("response headers");memcpy(extra,lines,size);extra[size]=0;free(lines);}
        int head=snprintf(response,sizeof(response),"HTTP/1.1 %d Fixture\r\nContent-Length: %zu\r\nContent-Type: application/json\r\n%s%sConnection: close\r\n\r\n",status,n,retry_header,extra);
        /* An optional prefix barrier: the first prefix-bytes of the body, a
         * prefix-sent marker, then the rest once release-prefix exists, so a
         * reader can observe a reply while it is still arriving. */
        size_t prefix=n;
        char prefix_path[4096];
        if(snprintf(prefix_path,sizeof(prefix_path),"%s/prefix-bytes",root)>=(int)sizeof(prefix_path)) fail("prefix path");
        if(!access(prefix_path,R_OK)){
            size_t size=0;char *limit=read_file(root,"prefix-bytes",&size);long wanted=strtol(limit,NULL,10);free(limit);
            if(wanted>=0&&(size_t)wanted<n)prefix=(size_t)wanted;
        }
        char truncate_path[4096];
        if(snprintf(truncate_path,sizeof(truncate_path),"%s/truncate",root)>=(int)sizeof(truncate_path)) fail("truncate path");
        int sent_body = head>0 && send_all(client,response,(size_t)head) && send_all(client,body,prefix);
        if(sent_body && prefix<n){
            FILE *sent=file(root,"prefix-sent","wb");fclose(sent);
            /* With truncate present the connection closes here: a reply
             * shorter than its Content-Length. */
            if(access(truncate_path,F_OK)!=0){
                char gate[4096];
                if(snprintf(gate,sizeof(gate),"%s/release-prefix",root)>=(int)sizeof(gate)) fail("prefix path");
                while(access(gate,F_OK)!=0){struct timespec pause={.tv_nsec=10000000L};while(nanosleep(&pause,&pause)&&errno==EINTR){}}
                sent_body = send_all(client,body+prefix,n-prefix);
            } else sent_body = 0;
        }
        if(timestamps && sent_body) write_stamp(root,count,"finished");
        free(body);close(client);
    }
}
