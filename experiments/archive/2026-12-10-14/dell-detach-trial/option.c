#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <mach/mach_error.h>
#include <mach/ndr.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct request { mach_msg_header_t head; NDR_record_t ndr; uint32_t option; uint32_t value; };
struct reply { mach_msg_header_t head; NDR_record_t ndr; kern_return_t status; uint32_t value; };
_Static_assert(sizeof(mach_msg_header_t)==24,"Unexpected Mach header ABI");
_Static_assert(sizeof(NDR_record_t)==8,"Unexpected NDR ABI");
_Static_assert(sizeof(struct request)==40,"Unexpected request ABI");
_Static_assert(sizeof(struct reply)==40,"Unexpected reply ABI");

static int rpc(mach_port_t server, int writing, uint32_t value, uint32_t *result) {
    union { struct request request; struct reply reply; unsigned char storage[256]; } msg={0};
    mach_port_t receive=MACH_PORT_NULL;
    mach_port_options_t options={.flags=MPO_REPLY_PORT};
    kern_return_t kr=mach_port_construct(mach_task_self(),&options,0,&receive);
    if (kr!=KERN_SUCCESS) { fprintf(stderr,"allocate: %s\n",mach_error_string(kr)); return 1; }
    msg.request.head.msgh_bits=MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND,MACH_MSG_TYPE_MAKE_SEND_ONCE);
    msg.request.head.msgh_size=writing ? 40 : 36;
    msg.request.head.msgh_remote_port=server;
    msg.request.head.msgh_local_port=receive;
    msg.request.head.msgh_id=writing ? 0x9d41 : 0x9d40;
    msg.request.ndr=NDR_record;
    msg.request.option=0x16;
    msg.request.value=value;
    mach_msg_id_t expected=msg.request.head.msgh_id+100;
    kr=mach_msg(&msg.request.head,MACH_SEND_MSG|MACH_RCV_MSG|MACH_SEND_TIMEOUT|MACH_RCV_TIMEOUT,
                msg.request.head.msgh_size,sizeof msg,receive,3000,MACH_PORT_NULL);
    if (kr!=KERN_SUCCESS) {
        fprintf(stderr,"%s transport: %s (0x%x)\n",writing ? "set" : "get",mach_error_string(kr),kr);
        mach_port_destruct(mach_task_self(),receive,0,0);
        return 1;
    }
    int failed=0;
    if ((msg.reply.head.msgh_bits&MACH_MSGH_BITS_COMPLEX) ||
        msg.reply.head.msgh_id!=expected || msg.reply.head.msgh_size<36) {
        fprintf(stderr,"Unexpected reply id=%d size=%u complex=%u\n",msg.reply.head.msgh_id,
                msg.reply.head.msgh_size,!!(msg.reply.head.msgh_bits&MACH_MSGH_BITS_COMPLEX));
        failed=1;
    } else if (msg.reply.ndr.int_rep!=NDR_record.int_rep) {
        fprintf(stderr,"Unexpected reply byte order\n"); failed=1;
    } else if (msg.reply.status!=KERN_SUCCESS) {
        fprintf(stderr,"%s server: %s (%d)\n",writing ? "set" : "get",
                mach_error_string(msg.reply.status),msg.reply.status); failed=1;
    } else if (!writing && (msg.reply.head.msgh_size!=40 || msg.reply.value>1)) {
        fprintf(stderr,"Unexpected boolean reply\n"); failed=1;
    } else if (writing && msg.reply.head.msgh_size!=36) {
        fprintf(stderr,"Unexpected setter reply size\n"); failed=1;
    } else if (!writing) *result=msg.reply.value;
    if (msg.reply.head.msgh_bits&MACH_MSGH_BITS_COMPLEX) mach_msg_destroy(&msg.reply.head);
    mach_port_destruct(mach_task_self(),receive,0,0);
    return failed;
}
int main(int argc,char **argv) {
    if (argc!=2 && argc!=3) return 2;
    int writing=argc==3 && !strcmp(argv[1],"set");
    if (!writing && (argc!=2 || strcmp(argv[1],"get"))) return 2;
    if (writing && strcmp(argv[2],"0") && strcmp(argv[2],"1")) return 2;
    void *h=dlopen("/System/Library/Frameworks/QuartzCore.framework/Versions/A/QuartzCore",RTLD_LAZY|RTLD_LOCAL);
    mach_port_t (*get_port)(uint64_t)=h ? dlsym(h,"CARenderServerGetServerPort") : NULL;
    const char *(*option_name)(uint32_t)=h ? dlsym(h,"CAGetDebugOptionEnvVariableName") : NULL;
    if (!get_port || !option_name) return 3;
    const char *name=option_name(0x16);
    if (!name || strcmp(name,"CA_DISABLE_DETACHED")) { fprintf(stderr,"Option identity mismatch\n"); return 3; }
    if (!CGMainDisplayID()) { fprintf(stderr,"No active WindowServer display session\n"); return 3; }
    mach_port_t server=get_port(0);
    mach_port_type_t type=0;
    if (!MACH_PORT_VALID(server) || mach_port_type(mach_task_self(),server,&type)!=KERN_SUCCESS ||
        !(type&MACH_PORT_TYPE_SEND)) { fprintf(stderr,"No render-server send right\n"); return 3; }
    uint32_t current=0;
    int failed=0;
    if (writing) {
        uint32_t desired=(uint32_t)(argv[2][0]-'0');
        failed=rpc(server,1,desired,&current);
        if (!failed) failed=rpc(server,0,0,&current);
        if (!failed && current!=desired) { fprintf(stderr,"Setter readback mismatch: requested=%u observed=%u\n",desired,current); failed=1; }
    } else failed=rpc(server,0,0,&current);
    mach_port_deallocate(mach_task_self(),server);
    if (!failed) printf("%u\n",current);
    return failed ? 1 : 0;
}
