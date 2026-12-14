#!/bin/bash
set -e
set -o pipefail
/usr/bin/notifyutil -1 com.jieniu.dell.transition.20261211.1.go
printf 'VM_IO_BEGIN '; /bin/date -u '+%Y-%m-%dT%H:%M:%SZ'
/usr/sbin/sysctl hw.memsize vm.swapusage
/usr/bin/vm_stat -c 37 1 | /usr/bin/awk '{print "VM|" $0; fflush()}' &
VM_JOB=$!
/usr/sbin/iostat -d -w 1 -c 37 disk0 | /usr/bin/awk '{print "IO|" $0; fflush()}' &
IO_JOB=$!
wait "$VM_JOB"
wait "$IO_JOB"
/usr/sbin/sysctl vm.swapusage
printf 'VM_IO_END '; /bin/date -u '+%Y-%m-%dT%H:%M:%SZ'
