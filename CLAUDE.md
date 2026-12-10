# CLAUDE.md

## What this is
QuadtreeMapping (IROS 2018, Wang, Ding, Shen: "Quadtree-Accelerated Real-Time Monocular Dense Mapping").
A ROS 1 node that takes a localized monocular camera (synchronized `sensor_msgs/Image` + `geometry_msgs/PoseStamped`,
e.g. from VINS-Mono) and produces dense depth maps in real time on an NVIDIA GPU. Depth is the Euclidean distance
along the pixel ray, not z. Branch `no_cudaopencv`: image undistortion runs with CPU OpenCV.

## Build
catkin package (`open_quadtree_mapping`), CUDA via `cuda_add_executable` (bundled `CMakeModules/FindCUDA.cmake`).
Compute capability is hard-coded to `sm_61` in `CMakeLists.txt` lines 11-12 (README tells the user to edit it).
Uses legacy CUDA texture references (`texture<...>`), so CUDA <= 11.x is required (removed in CUDA 12).
Deps: roscpp, cv_bridge, image_transport, pcl_ros, message_filters, OpenCV, Eigen, Boost.
`package.xml` lists `vikit_ros` but CMake does not use it.

## Run
`roslaunch open_quadtree_mapping example.launch` (camera intrinsics/distortion for the example bag, topics
`/mv_25001498/image_raw` and `/vins_estimator/camera_pose`), then `rosbag play open_quadtree_mapping.bag`
(example bag, 247 MB, Dropbox link in README). Outputs: `/open_quadtree_mapping/{depth,color_depth,debug,reference,pointcloud}`.

## Architecture
- `src/main_ros.cpp`: CUDA device check, ExactTime sync of image+pose, busy-spin loop.
- `src/depthmap_node.cpp`: reads params, builds undistort/resize maps, `Depthmap::add_frames`.
- `src/seed_matrix.cu` (`SeedMatrix`): per-frame pipeline: keyframe management, `lsd_semidense.cu` / `bpextract.cu`
  (quadtree-based matching cost + belief-propagation extraction), `quadtree.cu` (pixel quadtree levels),
  `depth_fusion.cu`, `depth_upsample.cu` (full-dense interpolation guided by intensity), `depth_extract.cu`.
- `src/publisher.cpp`: publishes depth, colour depth, debug, reference image, point cloud (world frame).

## Docker (replication)
- `Dockerfile`: `nvidia/cuda:11.1.1-devel-ubuntu20.04` + ROS Noetic; patches the copied CMakeLists in the image
  (sm_61 -> sm_86 via build arg `CUDA_ARCH`, C++11 -> C++14 for PCL 1.10). Upstream files are untouched.
- `docker/run_demo.sh` (default CMD): roscore (port 11749) + node + `rosbag play --duration=$DEMO_DURATION`
  + `docker/depth_recorder.py` (per-depth-map valid fraction / median depth, PNGs and `summary.txt` in /out),
  prints `[demo] RESULT: PASS|FAIL`. The bag is downloaded to `/data` if missing.
- GPU is required (no CPU path).

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/hkust-aerial-robotics__open_quadtree_mapping:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/hkust-aerial-robotics__open_quadtree_mapping:demo osrr/hkust-aerial-robotics__open_quadtree_mapping:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
