# open_quadtree_mapping (IROS 2018, "Quadtree-Accelerated Real-Time Monocular Dense Mapping")
# CUDA 11.1 (first CUDA with sm_86 / RTX 30xx, still supports legacy texture references)
# + ROS 1 Noetic on Ubuntu 20.04.
#
# Build:
#   docker build --progress=plain -t osrr/hkust-aerial-robotics__open_quadtree_mapping:demo .
#
# Demo (needs an NVIDIA GPU; the example bag, 247 MB, is downloaded from the authors'
# Dropbox into /data on first run unless it is already present in the mounted folder):
#   docker run --rm --gpus all --name osrr_quadtree -e ROS_DOMAIN_ID=49 \
#     -v <data>:/data -v <out>:/out \
#     osrr/hkust-aerial-robotics__open_quadtree_mapping:demo
#   -> plays the bag through the node, records /open_quadtree_mapping/depth,
#      prints per-depth-map statistics and "[demo] RESULT: PASS|FAIL",
#      writes color depth PNGs + summary.txt to /out.
#   Env: DEMO_DURATION (seconds of bag to play, default 60), ROS_MASTER_PORT (default 11749),
#        CUDA_ARCH (build arg, default 86).
FROM nvidia/cuda:11.1.1-devel-ubuntu20.04

ARG CUDA_ARCH=86
ENV DEBIAN_FRONTEND=noninteractive

# The NVIDIA apt repo in this old image uses a rotated signing key: drop it (CUDA is already installed).
RUN rm -f /etc/apt/sources.list.d/cuda*.list /etc/apt/sources.list.d/nvidia-ml*.list && \
    apt-get update && apt-get install -y --no-install-recommends curl gnupg2 lsb-release ca-certificates && \
    curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key -o /usr/share/keyrings/ros-archive-keyring.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] http://packages.ros.org/ros/ubuntu focal main" > /etc/apt/sources.list.d/ros1.list && \
    apt-get update && apt-get install -y --no-install-recommends \
      ros-noetic-ros-base ros-noetic-cv-bridge ros-noetic-image-transport ros-noetic-pcl-ros \
      ros-noetic-cmake-modules ros-noetic-message-filters ros-noetic-rosbag \
      python3-catkin-tools python3-numpy python3-opencv libeigen3-dev libboost-all-dev build-essential cmake && \
    rm -rf /var/lib/apt/lists/*

COPY . /catkin_ws/src/open_quadtree_mapping
# Patches applied to the copy only (upstream files untouched):
#  - compute capability 61 -> ${CUDA_ARCH} (README asks the user to edit lines 11-12)
#  - C++11 -> C++14 (PCL 1.10 in Noetic requires C++14)
RUN cd /catkin_ws/src/open_quadtree_mapping && \
    sed -i "s/sm_61/sm_${CUDA_ARCH}/g; s/compute_61/compute_${CUDA_ARCH}/g; s/-std=c++11/-std=c++14/" CMakeLists.txt && \
    grep -n "sm_\|std=" CMakeLists.txt && \
    . /opt/ros/noetic/setup.sh && cd /catkin_ws && catkin_make -DCMAKE_BUILD_TYPE=Release -j3

COPY docker/run_demo.sh docker/depth_recorder.py /demo/
RUN chmod +x /demo/run_demo.sh
CMD ["/demo/run_demo.sh"]
