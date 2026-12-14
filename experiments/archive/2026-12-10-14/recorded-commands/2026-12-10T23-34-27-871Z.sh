cat > /tmp/trace_faults.sh <<'EOF'
#!/bin/bash
echo "start=$(date +%H:%M:%S)"
prev_faults=$(vm_stat 2>/dev/null | awk '/Translation faults/{print $3}' | tr -d '.')
prev_ins=$(vm_stat 2>/dev/null | awk '/Pageins/{print $3}' | tr -d '.')
for i in $(seq 1 90); do
  f=$(vm_stat 2>/dev/null | awk '/Translation faults/{print $3}' | tr -d '.')
  ins=$(vm_stat 2>/dev/null | awk '/Pageins/{print $3}' | tr -d '.')
  ws=$(ps -o pcpu= -p "$(pgrep -x WindowServer)" 2>/dev/null | tr -d ' ')
  df=$(( f - prev_faults )); di=$(( ins - prev_ins ))
  echo "t=$(date +%H:%M:%S) faults_delta=${df} pageins_delta=${di} ws=${ws}"
  prev_faults=$f; prev_ins=$ins
  sleep 0.5
done
EOF
chmod +x /tmp/trace_faults.sh
nohup /tmp/trace_faults.sh > /tmp/faults.log 2>&1 &
echo "fault sampler started pid=$!"