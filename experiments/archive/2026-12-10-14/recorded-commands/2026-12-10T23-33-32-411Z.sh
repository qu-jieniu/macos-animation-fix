cat > /tmp/trace_transition.sh <<'EOF'
#!/bin/bash
WS=$(pgrep -x WindowServer)
echo "WindowServer pid=$WS  start=$(date +%H:%M:%S)"
# sample every 0.5s for 60s; capture WS cpu, GPU, swap, top-cpu-proc, and Dell link status
for i in $(seq 1 120); do
  ws=$(ps -o pcpu= -p "$WS" 2>/dev/null | tr -d ' ')
  gpu=$(ioreg -r -d 1 -w 0 -c IOAccelerator 2>/dev/null | grep -o '"Device Utilization %"=[0-9]*' | head -1 | grep -o '[0-9]*$')
  sw=$(sysctl -n vm.swapusage | awk -F'used = ' '{print $2}' | awk '{print $1}')
  # top cpu proc (excluding self)
  topcpu=$(ps -axo pcpu,comm -r 2>/dev/null | awk 'NR==2{printf "%s/%s",$1,$2}')
  echo "t=$(date +%H:%M:%S) ws=${ws} gpu=${gpu:-?} swap=${sw} top=${topcpu}"
  sleep 0.5
done
EOF
chmod +x /tmp/trace_transition.sh
nohup /tmp/trace_transition.sh > /tmp/transition.log 2>&1 &
echo "sampler started pid=$!"