cat > /tmp/sample_motion.sh <<'EOF'
#!/bin/bash
WS=$(pgrep -x WindowServer)
echo "WindowServer pid=$WS"
echo "now=$(date +%H:%M:%S)"
for i in $(seq 1 120); do
  cpu=$(ps -o pcpu= -p "$WS" 2>/dev/null | tr -d ' ')
  gpu=$(ioreg -r -d 1 -w 0 -c IOAccelerator 2>/dev/null | grep -o '"Device Utilization %"=[0-9]*' | head -1 | grep -o '[0-9]*$')
  load=$(sysctl -n vm.loadavg 2>/dev/null)
  echo "t=$(date +%H:%M:%S.%3N) ws_cpu=${cpu} gpu_dev=${gpu:-?} load=${load}"
  sleep 0.2
done
EOF
chmod +x /tmp/sample_motion.sh
nohup /tmp/sample_motion.sh > /tmp/motion.log 2>&1 &
echo "sampler started, pid=$!"