---
venue: IROS
year: 2018
repo: HKUST-Aerial-Robotics__open_quadtree_mapping
url: https://github.com/HKUST-Aerial-Robotics/open_quadtree_mapping
commit: 353eb7b
paper: Quadtree-Accelerated Real-Time Monocular Dense Mapping
languages: CUDA, C++
ros: ROS 1 Noetic
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, .dockerignore, docker/run_demo.sh, docker/depth_recorder.py
base_image: nvidia/cuda:11.1.1-devel-ubuntu20.04
gpu_required: "yes"
data: downloaded authors' example bag (open_quadtree_mapping.bag, 247 MB, Dropbox)
demo: plays the authors' garden example bag (images + VINS-Mono poses) through the CUDA node on the RTX 3090 and records/validates the published dense depth maps
run_command: docker build -t osrr/hkust-aerial-robotics__open_quadtree_mapping:demo . && docker run --rm --gpus all -e ROS_DOMAIN_ID=49 -v <data>:/data -v <out>:/out osrr/hkust-aerial-robotics__open_quadtree_mapping:demo
result: success
result_detail: "Whole 22.8 s example bag: 376 dense 752x480 depth maps on RTX 3090 (sm_86), mean valid-pixel fraction 0.62, median depth 3.15 m, ~12 ms GPU pipeline per frame"
fixes: compute capability sm_61 -> sm_86 (patched in image copy); -std=c++11 -> c++14 for PCL 1.10; CUDA 11.1 (texture references removed in CUDA 12); removed stale NVIDIA apt list; ROS key/repo via signed-by
image_size: 9.07 GB
build_minutes: 4
work_minutes: 30
date: "2026-12-10"
---

## Summary
QuadtreeMapping builds with CUDA 11.1 and ROS Noetic in Docker. It runs on the RTX 3090 with the authors' example bag
(hand-held camera in a garden, VINS-Mono poses). Over the whole bag it published 376 dense depth maps. Valid-pixel
coverage reached 0.8 to 0.86 once the first keyframes were converged (the mean over all maps, including the empty
warm-up maps, is 0.62). Depths are plausible: ground tiles 1.5 to 3 m, bushes and walls 4 to 14 m. The GPU pipeline
takes about 12 ms per frame (`clock()` timings printed by the node), which matches the paper's real-time claim.

## Repository
- Default branch `no_cudaopencv` (CPU OpenCV undistortion), HEAD 353eb7b. A catkin package with CUDA kernels
  (`seed_matrix.cu`, which includes the lsd_semidense, bpextract, quadtree, depth_fusion, depth_upsample and
  depth_extract kernels) and a ROS node (`main_ros.cpp`, `depthmap_node.cpp`, `publisher.cpp`).
- No Dockerfile and no tests. The README example is the authors' bag (Dropbox) plus `example.launch`.
- The compute capability is hard-coded (`sm_61`). The code uses legacy `texture<>` references, which means CUDA 11.x or older.

## Steps
1. Read the README, CMakeLists and sources. Chose `nvidia/cuda:11.1.1-devel-ubuntu20.04`, which was already local.
   CUDA 11.1 is the first release with sm_86 and the last major version with texture references. ROS Noetic was installed from packages.ros.org.
2. Dockerfile: removed the stale NVIDIA apt list (its signing key was rotated). The Dockerfile patches the *copied* CMakeLists in the image:
   `sm_61/compute_61 -> sm_86` (build arg `CUDA_ARCH`) and `-std=c++11 -> -std=c++14`, because PCL 1.10 headers need C++14.
   The first `catkin_make` built cleanly (the CUDA compile took about 15 s). Upstream files were not changed.
3. Wrote `docker/run_demo.sh`: roscore on port 11749, `roslaunch example.launch`, a recorder, and `rosbag play --duration=60`.
   `docker/depth_recorder.py` subscribes to `/open_quadtree_mapping/{depth,color_depth,reference}`, prints statistics for each map,
   saves PNGs and `summary.txt`, and passes if there are at least 10 maps, the mean valid fraction is above 0.5 and the median depth is between 0.2 and 50 m.
4. First run: `ROS_DISTRO: unbound variable` because `set -u` clashed with the ROS setup.bash. Removed `set -u`, rebuilt.
5. Second run: PASS. GPU idle before (37 °C, no other compute processes), 47 °C at the end, about 430 MiB used by the node.
   I inspected one saved colour depth map next to its reference image. It is dense, with a smooth near-to-far gradient
   from the ground plane to the bushes, and black (invalid) areas at textureless or out-of-view regions.

## Result
```
NVIDIA GeForce RTX 3090, 96 MiB, 37
Using GPU device 0: "NVIDIA GeForce RTX 3090" with compute capability 8.6
[recorder] depth #20 752x480 valid=0.860 median=5.54m p5=1.99 p95=11.56
[recorder] depth #100 752x480 valid=0.832 median=4.97m p5=2.79 p95=10.31
[recorder] depth #200 752x480 valid=0.556 median=2.70m p5=1.57 p95=5.41
[recorder] depth #376 752x480 valid=0.810 median=3.87m p5=1.65 p95=14.11
[recorder] depth_maps=376 mean_valid_fraction=0.620 median_of_median_depth_m=3.15 min_median_depth_m=0.00 max_median_depth_m=5.57
[demo] node published depth maps: 376
[demo] RESULT: PASS (376 dense depth maps, mean valid fraction 0.620, median depth 3.15 m)
```
Mean per-stage times from the node log (ms, `clock()`): prepare image 3.4, add image 0.2, semidense 1.0
(bp extract 2.35, quadtree 0.18), full dense 7.4 (cost normalize 2.6, global upsample 2.3). That is about 12 ms per frame.

## How to reproduce
```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/HKUST-Aerial-Robotics__open_quadtree_mapping.git
cd HKUST-Aerial-Robotics__open_quadtree_mapping
docker build --progress=plain -t osrr/hkust-aerial-robotics__open_quadtree_mapping:demo .   # --build-arg CUDA_ARCH=75 etc. for other GPUs
docker run --rm --gpus all --name osrr_quadtree -e ROS_DOMAIN_ID=49 \
  -v <data>:/data -v <out>:/out osrr/hkust-aerial-robotics__open_quadtree_mapping:demo
```
The bag (247 MB) is downloaded into `<data>` if it is not there. `<out>` receives the logs, `summary.txt` and the colour depth and reference PNGs.

## Limitations / notes
- No ground truth comes with the bag, so this check is qualitative and statistical (density, depth range, run time). It does not reproduce the paper's quantitative tables (TUM/ICL-NUIM).
- GPU only. There is no CPU path.
- The first maps after start-up are empty (valid=0) until the first keyframe converges. Coverage then stays at 0.55 to 0.86.
- The node busy-spins (`while(ros::ok()) spinOnce()`), so it keeps one CPU core at 100 %.
- Large image (9 GB) because it is based on the CUDA devel image.
