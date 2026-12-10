#!/bin/bash
# Headless demo: roscore + open_quadtree_mapping_node (GPU) + rosbag play + depth recorder.
set +u
source /opt/ros/noetic/setup.bash
source /catkin_ws/devel/setup.bash
PORT=${ROS_MASTER_PORT:-11749}
export ROS_MASTER_URI=http://localhost:$PORT ROS_HOSTNAME=localhost
DATA=${DATA_DIR:-/data}; OUT=${OUT_DIR:-/out}; DUR=${DEMO_DURATION:-60}
BAG=$DATA/open_quadtree_mapping.bag
URL="https://www.dropbox.com/s/xuae1kxuulcf11z/open_quadtree_mapping.bag?dl=1"
mkdir -p "$DATA" "$OUT"
if [ ! -s "$BAG" ]; then
  echo "[demo] downloading example bag (247 MB)"; curl -sSL -o "$BAG" "$URL" || { echo "[demo] RESULT: FAIL (download)"; exit 1; }
fi
nvidia-smi --query-gpu=name,memory.used,temperature.gpu --format=csv,noheader || true
roscore -p $PORT > $OUT/roscore.log 2>&1 &
for i in $(seq 30); do rosparam list >/dev/null 2>&1 && break; sleep 0.5; done
roslaunch -p $PORT open_quadtree_mapping example.launch > $OUT/node.log 2>&1 &
python3 /demo/depth_recorder.py 2>&1 | tee $OUT/recorder.log &
REC=$!
sleep 5
echo "[demo] playing $DUR s of the bag"
rosbag play -q --duration=$DUR "$BAG"
sleep 3
touch /tmp/stop_recorder
wait $REC
nvidia-smi --query-gpu=name,memory.used,temperature.gpu --format=csv,noheader || true
echo "[demo] node timing (last 5 frames, ms):"
grep "till all end cost" $OUT/node.log | tail -5
grep -c "INFO: publishing depth map" $OUT/node.log | sed 's/^/[demo] node published depth maps: /'
rosnode kill -a >/dev/null 2>&1; kill %2 %1 2>/dev/null; sleep 1
N=$(sed -n 's/depth_maps=//p' $OUT/summary.txt | head -1)
V=$(sed -n 's/mean_valid_fraction=//p' $OUT/summary.txt)
M=$(sed -n 's/median_of_median_depth_m=//p' $OUT/summary.txt)
if python3 -c "import sys; sys.exit(0 if int('$N')>=10 and float('${V:-0}')>0.5 and 0.2<float('${M:-0}')<50 else 1)"; then
  echo "[demo] RESULT: PASS ($N dense depth maps, mean valid fraction $V, median depth $M m)"; exit 0
else
  echo "[demo] RESULT: FAIL (depth_maps=$N valid=$V median=$M)"; exit 1
fi
