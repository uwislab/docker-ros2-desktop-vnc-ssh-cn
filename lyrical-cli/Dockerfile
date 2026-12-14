# https://github.com/Tiryoh/docker-ros2-desktop-vnc
# Copyright 2020-2026 Tiryoh<tiryoh@gmail.com>
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#
# Command-line (headless) image: ROS 2 + OpenSSH + build toolchain only.
# No desktop, no VNC, no VSCodium, no rviz2, no simulator: RViz and Gazebo run
# on the student laptop and join the same DDS domain. See README "Command-line images".

FROM ubuntu:resolute-20261123

# Automatic platform ARGs in the global scope
# https://docs.docker.com/reference/dockerfile/#automatic-platform-args-in-the-global-scope
ARG TARGETPLATFORM
ARG TARGETARCH

# The QEMU_CPU option is used to speed up arm64 image builds,
# amd64 is unaffected as it does not use QEMU.
# This environment variable is only declared at build time.
ARG QEMU_CPU

LABEL maintainer="Tiryoh<tiryoh@gmail.com>"

SHELL ["/bin/bash", "-c"]

ENV ROS_DISTRO=lyrical
ENV LANG=C.UTF-8

# Upgrade OS
RUN apt-get update -q && \
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y && \
    apt-get autoclean && \
    apt-get autoremove && \
    rm -rf /var/lib/apt/lists/*

# SSH daemon, init, locale and the build toolchain students need in the container
# The openssh-server postinst generates host keys at install time; delete them in the same
# layer so that every container creates its own at first start (see entrypoint.sh).
RUN apt-get update -q && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        openssh-server tini sudo locales tzdata bash-completion \
        curl wget git vim nano less procps \
        build-essential cmake ccache \
        python3-pip python3-setuptools && \
    rm -f /etc/ssh/ssh_host_* && \
    apt-get autoclean && \
    apt-get autoremove && \
    rm -rf /var/lib/apt/lists/*

# Install ROS
# The official ROS 2 install docs resolve ros-apt-source from the latest GitHub
# release with this command:
# ROS_APT_SOURCE_VERSION=$(curl -s https://api.github.com/repos/ros-infrastructure/ros-apt-source/releases/latest | grep -F "tag_name" | awk -F'"' '{print $4}')
# Pin it here for reproducible Docker builds; update it via GitHub Actions.
ARG ROS_APT_SOURCE_VERSION=1.3.0

RUN apt-get update -q && \
    curl -L -o /tmp/ros2-apt-source.deb "https://github.com/ros-infrastructure/ros-apt-source/releases/download/${ROS_APT_SOURCE_VERSION}/ros2-apt-source_${ROS_APT_SOURCE_VERSION}.$(. /etc/os-release && echo ${UBUNTU_CODENAME:-${VERSION_CODENAME}})_all.deb" && \
    dpkg -i /tmp/ros2-apt-source.deb && \
    rm -f /tmp/ros2-apt-source.deb && \
    rm -rf /var/lib/apt/lists/*

# ---- ROS 功能包
# Only the packages whose processes actually run inside the container.
# Deliberately NOT installed (see docs/superpowers/specs/2026-12-15-ros2-cli-images-design.md §5):
#   ros-<distro>-nav2-bringup / navigation2  - hard-depend on slam-toolbox, and on Jazzy+ they pull
#                                              ros-gz-sim and the turtlebot sim demos back onto the server
#   moveit2 (metapackage), moveit-ros-visualization, moveit-visual-tools, moveit-setup-assistant
#                                              GUI-only; drag Qt/OGRE/rviz
#   ros-<distro>-rviz2, ros-gz*, gazebo*     - rendering and simulation belong to the laptop
# Keep every name explicit: installing a metapackage "to fix" a missing name re-introduces the GUI stack.
# No DDS package is listed on purpose: ros-base already ships the Fast DDS CLI
# (fastdds, fast-discovery-server, ros-discovery), which is what the discovery server needs.
RUN apt-get update -q && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ros-${ROS_DISTRO}-ros-base \
    python3-argcomplete \
    python3-colcon-common-extensions \
    python3-rosdep \
    python3-vcstool \
    ros-${ROS_DISTRO}-nav2-common \
    ros-${ROS_DISTRO}-nav2-core \
    ros-${ROS_DISTRO}-nav2-msgs \
    ros-${ROS_DISTRO}-nav2-util \
    ros-${ROS_DISTRO}-nav2-costmap-2d \
    ros-${ROS_DISTRO}-nav2-map-server \
    ros-${ROS_DISTRO}-nav2-amcl \
    ros-${ROS_DISTRO}-nav2-planner \
    ros-${ROS_DISTRO}-nav2-navfn-planner \
    ros-${ROS_DISTRO}-nav2-controller \
    ros-${ROS_DISTRO}-nav2-dwb-controller \
    ros-${ROS_DISTRO}-nav2-mppi-controller \
    ros-${ROS_DISTRO}-nav2-regulated-pure-pursuit-controller \
    ros-${ROS_DISTRO}-nav2-bt-navigator \
    ros-${ROS_DISTRO}-nav2-behaviors \
    ros-${ROS_DISTRO}-nav2-smoother \
    ros-${ROS_DISTRO}-nav2-velocity-smoother \
    ros-${ROS_DISTRO}-nav2-waypoint-follower \
    ros-${ROS_DISTRO}-nav2-lifecycle-manager \
    ros-${ROS_DISTRO}-nav2-collision-monitor \
    ros-${ROS_DISTRO}-slam-toolbox \
    ros-${ROS_DISTRO}-moveit-core \
    ros-${ROS_DISTRO}-moveit-ros-planning \
    ros-${ROS_DISTRO}-moveit-ros-move-group \
    ros-${ROS_DISTRO}-moveit-ros-perception \
    ros-${ROS_DISTRO}-moveit-configs-utils \
    ros-${ROS_DISTRO}-moveit-msgs \
    ros-${ROS_DISTRO}-xacro \
    ros-${ROS_DISTRO}-joint-state-publisher \
    ros-${ROS_DISTRO}-twist-stamper && \
    rosdep init && \
    rm -rf /var/lib/apt/lists/*

RUN rosdep update

# Chinese locale for terminal output (input methods and CJK fonts belong to the laptop)
RUN locale-gen en_US.UTF-8 zh_CN.UTF-8 && update-locale LANG=C.UTF-8

# sshd hardening through a drop-in; host keys are generated at first start
RUN mkdir -p /etc/ssh/sshd_config.d && \
    printf '%s\n' \
        'PermitRootLogin no' \
        'PasswordAuthentication yes' \
        'UsePAM yes' \
        'X11Forwarding no' \
        'PrintMotd no' \
        'AcceptEnv LANG LC_*' \
        > /etc/ssh/sshd_config.d/10-cli.conf

# Trim documentation only. Never delete *.a here: it removes libc_nonshared.a and
# libgcc.a and breaks the compiler inside the container, which students rely on.
RUN rm -rf /usr/share/doc/* /usr/share/man && \
    apt-get clean

# Enable apt-get completion after running `apt-get update` in the container
RUN rm /etc/apt/apt.conf.d/docker-clean

COPY ./entrypoint.sh /
RUN chmod 755 /entrypoint.sh
ENTRYPOINT ["/usr/bin/tini","--","/entrypoint.sh"]

ENV USER=ubuntu
EXPOSE 22
