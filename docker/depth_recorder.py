#!/usr/bin/env python3
"""Records /open_quadtree_mapping/depth and color_depth, prints per-map stats, writes summary."""
import os, sys, time
import numpy as np
import cv2
import rospy
from sensor_msgs.msg import Image

OUT = os.environ.get("OUT_DIR", "/out")
stats = []
saved = 0

def to_np(msg, dtype, ch):
    a = np.frombuffer(msg.data, dtype=dtype)
    return a.reshape(msg.height, msg.width, ch) if ch > 1 else a.reshape(msg.height, msg.width)

def on_depth(msg):
    d = to_np(msg, np.float32, 1)
    valid = d > 0.1
    frac = float(valid.mean())
    med = float(np.median(d[valid])) if valid.any() else 0.0
    p5, p95 = (np.percentile(d[valid], [5, 95]) if valid.any() else (0.0, 0.0))
    stats.append((msg.header.stamp.to_sec(), frac, med, p5, p95))
    print("[recorder] depth #%d %dx%d valid=%.3f median=%.2fm p5=%.2f p95=%.2f"
          % (len(stats), msg.width, msg.height, frac, med, p5, p95), flush=True)

def on_color(msg):
    global saved
    n = len(stats)
    if n % 20 == 1 and saved < 10:
        cv2.imwrite(os.path.join(OUT, "color_depth_%03d.png" % n), to_np(msg, np.uint8, 3))
        saved += 1

def on_ref(msg):
    n = len(stats)
    if n % 20 == 1:
        cv2.imwrite(os.path.join(OUT, "reference_%03d.png" % n), to_np(msg, np.uint8, 1))

rospy.init_node("depth_recorder")
rospy.Subscriber("/open_quadtree_mapping/depth", Image, on_depth, queue_size=100)
rospy.Subscriber("/open_quadtree_mapping/color_depth", Image, on_color, queue_size=100)
rospy.Subscriber("/open_quadtree_mapping/reference", Image, on_ref, queue_size=100)
stop = os.environ.get("RECORDER_STOP_FILE", "/tmp/stop_recorder")
while not rospy.is_shutdown() and not os.path.exists(stop):
    time.sleep(0.2)

s = np.array([x[1:] for x in stats]) if stats else np.zeros((0, 4))
lines = ["depth_maps=%d" % len(stats)]
if len(stats):
    lines += ["mean_valid_fraction=%.3f" % s[:, 0].mean(),
              "median_of_median_depth_m=%.2f" % np.median(s[:, 1]),
              "min_median_depth_m=%.2f max_median_depth_m=%.2f" % (s[:, 1].min(), s[:, 1].max())]
with open(os.path.join(OUT, "summary.txt"), "w") as f:
    f.write("\n".join(lines) + "\n")
    for row in stats:
        f.write("%.3f %.4f %.3f %.3f %.3f\n" % row)
print("[recorder] " + " ".join(lines), flush=True)
ok = len(stats) >= 10 and s[:, 0].mean() > 0.5 and 0.2 < np.median(s[:, 1]) < 50
sys.exit(0 if ok else 1)
