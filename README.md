# docker-ros2-desktop-vnc
# docker-ros2-desktop-vnc-ssh-cn

Dockerfiles to provide HTML5 VNC interface to access Ubuntu Desktop + ROS2, based on [AtsushiSaito/docker-ubuntu-sweb](https://github.com/AtsushiSaito/docker-ubuntu-sweb)

# Instructions for Using docker-ros2-desktop-vnc (SSH Enhanced Chinese Version)

## 1. Load the Docker Image
Use the following command to load the Docker image:
```bash
docker load -i ros2-desktop-vnc-humble-arm64.docker.tar
```

## 2. Run the Docker Container
Run the loaded image with port mapping and other necessary configurations:
```bash
docker run -p 6080:80 -p 6022:22 --security-opt seccomp=unconfined --shm-size=4g tiryoh/ros2-desktop-vnc:humble-amd64
```
### Parameter Explanations
- `-p 6080:80`: Maps port 80 of the container to port 6080 of the host, used for accessing the desktop environment via a browser.
- `-p 6022:22`: Maps port 22 of the container to port 6022 of the host, used for accessing the container via SSH.
- `--security-opt seccomp=unconfined`: Allows the container to use unrestricted system calls; this parameter is required for starting Ubuntu Jammy-based images in some environments.
- `--shm-size=4g`: Sets the shared memory size to 4GB.

## 3. Access the Desktop Environment
Access `http://127.0.0.1:6080/` in your browser to enter the Ubuntu desktop environment.

### How to Use Chinese Input Method
There is a shortcut for "IBus Chinese Input Method" on the desktop; click this shortcut to enable the Chinese input method.

## 4. Access the Container via SSH
The container has SSH service enabled, with the default username and password both being `ubuntu`. You can access the container via SSH using the following methods:

### Using Command Line Tools
Enter the following command in the terminal:
```bash
ssh ubuntu@127.0.0.1 -p 6022
```

### Using Trace's Remote Explorer
Enter the address `ssh ubuntu@127.0.0.1 -p 6022` in Trace's Remote Explorer to open files inside the container.

## 5. Notes on Data Saving
Files inside the container will be lost when the container stops. To avoid data loss, it is recommended to follow these steps:

### Using Trace Development Workflow
1. **Connect to the Container**: Connect to the inside of the container via Trace's Remote Explorer.
2. **Clone Code**: Execute the following command in Trace's terminal to clone the robot code repository:
   ```bash
   git clone <your code repository URL>
   ```
3. **Compile Code**: Compile the code in the container using Trace's terminal:
   ```bash
   cd <project directory>
   colcon build --packages-select <package name>
   ```
4. **Commit Code**: Use Trace's Git tools to commit and push code to GitHub:
   - After modifying code in Trace, view changes via the Source Control panel.
   - Enter a commit message and click Commit.
   - Use the Push button to push changes to the GitHub remote repository.

**Note**: After each development session, ensure that code is committed to remote storage such as GitHub to prevent data loss when the container stops.

## Command-line images (`<distro>-cli`)

The `-cli` images run ROS 2 nodes only: no desktop environment, no VNC, no browser. They are meant for teaching deployments where the container hosts the nodes (Nav2, slam_toolbox, MoveIt) while every student views the result with RViz2 on their own machine and logs in over SSH. The desktop images (`:<distro>`) stay the default recommendation for everything else.

| Distro | CI |
| --- | --- |
| Humble CLI | [![Humble CLI](https://github.com/uwislab/docker-ros2-desktop-vnc-ssh-cn/actions/workflows/deploy-humble-cli.yml/badge.svg)](https://github.com/uwislab/docker-ros2-desktop-vnc-ssh-cn/actions/workflows/deploy-humble-cli.yml) |
| Jazzy CLI | [![Jazzy CLI](https://github.com/uwislab/docker-ros2-desktop-vnc-ssh-cn/actions/workflows/deploy-jazzy-cli.yml/badge.svg)](https://github.com/uwislab/docker-ros2-desktop-vnc-ssh-cn/actions/workflows/deploy-jazzy-cli.yml) |
| Lyrical CLI | [![Lyrical CLI](https://github.com/uwislab/docker-ros2-desktop-vnc-ssh-cn/actions/workflows/deploy-lyrical-cli.yml/badge.svg)](https://github.com/uwislab/docker-ros2-desktop-vnc-ssh-cn/actions/workflows/deploy-lyrical-cli.yml) |

### Run one container per student

```sh
docker run -d --name s01 \
  -p 127.0.0.1:6001:22 \
  --memory=2g --cpus=2 \
  -e PASSWORD=<this-student-password> \
  -v ros2-home-s01:/home/ubuntu \
  tiryoh/ros2-desktop-vnc:humble-cli

ssh -p 6001 ubuntu@127.0.0.1
```

`PASSWORD` is the source of truth and is re-applied on every start, so pass it in the `docker run` command instead of running `passwd` inside the container: a password changed in the container is overwritten again by `docker restart`. Without `PASSWORD` the password stays `ubuntu` and the entrypoint logs a warning about it. For a class, give every student their own host port and their own volume — the teaching note below numbers them `6001`…`6020` — and publish on `127.0.0.1` as above instead of exposing port 22 on all interfaces.

- `-v <volume>:/home/ubuntu` is what keeps the work of a student alive across container replacements. If you pass `USER=alice`, mount the volume at `/home/alice` instead; the entrypoint creates that user and its home directory.
- `USER=root` is refused on purpose: the container exits immediately because root SSH login is disabled.
- `:latest` belongs to the desktop images only. A command-line image must always be pulled with an explicit `<distro>-cli` tag.
- There is no port `80` and no seccomp workaround to add; SSH is the only exposed service.
- To let RViz2 on a student laptop see the topics of a container on another machine, see §4.1 of [开展教学的方法.md](./开展教学的方法.md):
  three discovery setups are compared there and all of them were measured, including the one Humble needs
  (`ROS_AUTOMATIC_DISCOVERY_RANGE=OFF` plus `ROS_STATIC_PEERS`) and the `ROS_SUPER_CLIENT=true` that
  Fast DDS 3.x requires when you use a Discovery Server. That section also states the prerequisite: the container
  needs an address that is reachable from the LAN (macvlan or `--network=host`), because DDS user data travels
  directly between participants and a published SSH port does not carry it.

### Sizing `--memory`

| Lab activity | Suggestion |
| --- | --- |
| Editing code, DDS topics, rosbag recording | `--memory=1g --cpus=2` |
| Nav2 servers + slam_toolbox at the same time | `--memory=2g --cpus=2` |
| MoveIt (`move_group` plus controllers) | `--memory=3g --cpus=2` |

Packages that are installed but not running cost disk only. Measured on `humble-cli`: an idle container reports 2.5 MiB in `docker stats`, `planner_server` 26 MB, a full Nav2 stack running in composition 97 MB at about 3 % of one core, and `sync_slam_toolbox_node` 34 MB while idle. Size `--memory` by what runs at the same time, not by what is installed. `1g` is the floor rather than the default because a `colcon build` of a mid-sized package peaks well above that in gcc.

### Deliberately not installed

| Not installed | Why | Where to run it instead |
| --- | --- | --- |
| `rviz2` and the other Qt/OGRE GUI packages | rendering belongs on the machine that shows the image | RViz2 installed on the student laptop |
| Gazebo, `ros_gz`, `gz-*` simulation packages | same reason, and they are the heaviest dependency trees in the ROS 2 ecosystem | Gazebo on the student laptop, or a separate simulation container |
| `nav2_bringup`, the `navigation2` metapackage, the `moveit2` metapackage | they pull the simulation and GUI stacks above; the servers are installed one by one instead | launch the servers directly, e.g. `ros2 run nav2_planner planner_server` |
| The VNC/web desktop stack, Firefox, VSCodium | there is no display in this image | SSH with your own editor, or VS Code Remote-SSH |

What is installed: `ros-base`, the build toolchain (`build-essential`, `cmake`, `colcon`, `rosdep`, `vcstool`, `ccache`), the Nav2 server packages (planner, controller, behaviours, smoother, bt navigator, costmap 2d, map server, AMCL, lifecycle manager, collision monitor), `slam_toolbox`, and the MoveIt server subset (`moveit_core`, `moveit_ros_planning`, `moveit_ros_move_group`, `moveit_ros_perception`, configs utils, msgs).

### Distro availability

| Distro | Tag | Ubuntu base |
| --- | --- | --- |
| Humble | `:humble-cli` | 22.04 |
| Jazzy | `:jazzy-cli` | 24.04 |
| Lyrical | `:lyrical-cli` | 26.04 |
| Rolling | not published | Nav2, slam_toolbox and MoveIt do not ship Rolling binaries yet, so a `rolling-cli` image could not run the same stack as the other three; it will be added once they do. |

课程侧的完整部署说明（学生本机 RViz2、Fast DDS Discovery Server、按学号分配端口与资源上限）见 [开展教学的方法.md](./开展教学的方法.md)。

# The following is the description of the original project

ROS 1 version: https://github.com/Tiryoh/docker-ros-desktop-vnc

![animation](https://github.com/user-attachments/assets/137a5272-f6a3-490f-8bfc-168d082ac949)

There are official ROS 2 Docker images provided by Open Robotics.  
https://github.com/osrf/docker_images/blob/master/README.md#official-library

このツールの詳細については以下の記事で紹介しています。  
The details of these tools are written in Japanese on this page.  
https://memoteki.net/archives/2955

| Distro | CI |
| --- | --- |
| Humble | [![Humble](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-humble.yml/badge.svg)](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-humble.yml) |
| Iron | [![Iron](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-iron.yml/badge.svg)](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-iron.yml) |
| Jazzy | [![Jazzy](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-jazzy.yml/badge.svg)](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-jazzy.yml) |
| Lyrical | [![Lyrical](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-lyrical.yml/badge.svg)](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-lyrical.yml) |
| Rolling | [![Rolling](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-rolling.yml/badge.svg)](https://github.com/Tiryoh/docker-ros2-desktop-vnc/actions/workflows/deploy-rolling.yml) |

| Registry | Pulls (all time) | Pulls / week | Pulls / month |
| --- | --- | --- | --- |
| Docker Hub<br>(`tiryoh/ros2-desktop-vnc`) | [![Docker Hub pulls](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FTiryoh%2Foci-registry-stats%2Fmain%2Fdata%2Fshields%2Fdockerhub_ros2_desktop_vnc_total.json)](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc) | [![Docker Hub pulls per week](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FTiryoh%2Foci-registry-stats%2Fmain%2Fdata%2Fshields%2Fdockerhub_ros2_desktop_vnc_weekly.json)](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc) | [![Docker Hub pulls per month](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FTiryoh%2Foci-registry-stats%2Fmain%2Fdata%2Fshields%2Fdockerhub_ros2_desktop_vnc_monthly.json)](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc) |
| GHCR<br>(`ghcr.io/tiryoh/ros2-desktop-vnc`) | [![GHCR downloads](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FTiryoh%2Foci-registry-stats%2Fmain%2Fdata%2Fshields%2Fghcr_ros2_desktop_vnc_package_total.json)](https://github.com/Tiryoh/docker-ros2-desktop-vnc/pkgs/container/ros2-desktop-vnc) | [![GHCR downloads per week](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FTiryoh%2Foci-registry-stats%2Fmain%2Fdata%2Fshields%2Fghcr_ros2_desktop_vnc_package_weekly.json)](https://github.com/Tiryoh/docker-ros2-desktop-vnc/pkgs/container/ros2-desktop-vnc) | [![GHCR downloads per month](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FTiryoh%2Foci-registry-stats%2Fmain%2Fdata%2Fshields%2Fghcr_ros2_desktop_vnc_package_monthly.json)](https://github.com/Tiryoh/docker-ros2-desktop-vnc/pkgs/container/ros2-desktop-vnc) |

## Quick Start

Run the docker container and access with port `6080`.  
Change the `shm-size` value depending on the situation.

```
docker run -p 6080:80 --shm-size=512m ghcr.io/tiryoh/ros2-desktop-vnc:lyrical
```

Browse http://127.0.0.1:6080/.

### Troubleshooting GUI applications

Some GUI applications may not work correctly when their system calls are blocked by Docker's default seccomp profile. Reported symptoms include Gazebo displaying a blank window and VSCodium failing to launch. This may also occur with Docker Desktop on macOS.

If you encounter these symptoms, retry with the seccomp profile disabled:

```sh
docker run -p 6080:80 --security-opt seccomp=unconfined --shm-size=512m ghcr.io/tiryoh/ros2-desktop-vnc:lyrical
```

> [!WARNING]
> `seccomp=unconfined` disables Docker's default system call filtering and reduces container isolation. Update Docker Engine or Docker Desktop first, and use this workaround only when necessary with a trusted image.

This workaround was originally introduced for an incompatibility between newer glibc in the container and older Docker seccomp implementations ([#56](https://github.com/Tiryoh/docker-ros2-desktop-vnc/pull/56)), and was later required to resolve GUI blackout issues ([#94](https://github.com/Tiryoh/docker-ros2-desktop-vnc/pull/94)).

![default desktop](https://github.com/user-attachments/assets/29ff479f-de54-4032-995d-d1be244ff4e7)

## Adoption

This section lists books, educational institutions, conferences, and software projects that use this project.
The examples include use of the [ROS 1 version](https://github.com/Tiryoh/docker-ros-desktop-vnc), which is part of this project.
If you use this project in a book, course, event, or software project, pull requests adding it to this list are welcome.

このプロジェクトを利用している書籍・教育機関・カンファレンス・ソフトウェアプロジェクトの事例です。
このプロジェクトの一部である [ROS 1 版](https://github.com/Tiryoh/docker-ros-desktop-vnc) の利用も含みます。
利用事例があれば、このリストへの追加 PR をお待ちしています。

### Books

This project is introduced in the following books.

* 小倉崇『ROSではじめるロボットプログラミング［改訂版］』工学社, 2021  
  https://www.kohgakusha.co.jp/books/detail/978-4-7775-2168-5
* 出村公成, 萩原良信, 升谷保博, タン ジェフリー トゥ チュアン『ROS 2とPythonで作って学ぶAIロボット入門 改訂第2版』講談社, 2025  
  https://www.kspub.co.jp/book/detail/5386163.html

### Educational institutions and conferences

Publicly documented use by educational institutions and conferences.

| Institution / conference | How this project is used | ROS 2 distro |
| --- | --- | --- |
| [The University of Tokyo — システム情報工学演習第三 (2022)](https://catalog.he.u-tokyo.ac.jp/detail?code=FEN-MP4702S1&year=2022) | Instructor Hideki Takase [reported using a Docker + VNC environment](https://x.com/takasehideki/status/1528993842900652032) for a 115-minute hands-on ROS 2 session. | Not specified |
| [The University of Tokyo, Matsuo-Iwasawa Lab — Physical AI course](https://skinny-chord-c58.notion.site/5-ROS-2-2-2-2049a7a1061380fc8928e500eafc57d0) | Lecture materials document use of `tiryoh/ros2-desktop-vnc:humble` and a course-specific derivative image. | Humble |
| [Kanazawa Institute of Technology — Robot Programming II](https://demura.net/education/lecture/22282.html) | The course uses the [AI Robot Book image](https://github.com/AI-Robot-Book/docker-ros2-desktop-ai-robot-book), which is modeled after this project's Foxy image. | Foxy-based derivative |
| [The University of Texas at Dallas — CS 6341 Robotics](https://labs.utdallas.edu/irvl/courses/fall-2025-cs-6341-robotics/) | The course page recommends this project as a useful Docker-based ROS desktop environment for Mac users. | Not specified |
| [FH Aachen — ROS-I Academy](https://ros2.fh-aachen.de/summer_school/Day0/setup.html) | Student setup instructions run `tiryoh/ros2-desktop-vnc:foxy`. | Foxy |
| [Brandeis University — Autonomous Robotics Lab](https://campus-rover.gitbook.io/lab-notebook/fiiva/ros2_docker-tutorial) | The ROS 2 Docker tutorial runs `tiryoh/ros2-desktop-vnc:iron`. | Iron |
| [The University of Hong Kong — Robocon training](https://docs.m2stud.io/cs/linux/setup/) | Software trainee materials run `tiryoh/ros2-desktop-vnc:jazzy`. | Jazzy |
| [Georgia Tech RoboJackets — ROS and C++ introduction](https://rj-rc-software.readthedocs.io/en/latest/introduction.html) | Introductory materials run `ghcr.io/tiryoh/ros2-desktop-vnc:humble`. | Humble |
| [ROSCon 2025/2026 — ROS 2 Networking Redefined: Deep Dive into RMW Zenoh workshop](https://github.com/ZettaScaleLabs/roscon2025_workshop) | The hands-on workshop's multi-container Docker environment is based on this project. | Jazzy |

### Projects and derivatives

Software projects and reusable images that use this image or adapt its Dockerfiles.

* [AI-Robot-Book-Humble](https://github.com/AI-Robot-Book-Humble)  
  Support materials for『ROS 2とPythonで作って学ぶAIロボット入門 改訂第2版』. The Docker environment is based on the Humble image of this repository.
* [OUXT-Polaris/ros_handson](https://github.com/OUXT-Polaris/ros_handson)  
  ROS 2 hands-on materials. Uses `tiryoh/ros2-desktop-vnc:humble` as the base image.
* [unity3d-jp/Unity-ROS-MobileRobot-UI-Tutorial](https://github.com/unity3d-jp/Unity-ROS-MobileRobot-UI-Tutorial)  
  Unity Japan tutorial for mobile robot UI with Unity and ROS. Uses `tiryoh/ros-desktop-vnc:melodic` from the [ROS 1 version](https://github.com/Tiryoh/docker-ros-desktop-vnc) as the base image.
* [Unity-Technologies/Robotics-Nav2-SLAM-Example](https://github.com/Unity-Technologies/Robotics-Nav2-SLAM-Example)  
  Official Unity Robotics example for Nav2 + SLAM. The ROS 2 Docker environment is adapted from this repository.

## Build

To build Docker image from this Dockerfile, run the following command.

* humble
```sh
# using "docker build"
cd humble && docker build -t tiryoh/ros2-desktop-vnc:humble .
# using "docker buildx" (amd64)
cd humble && docker buildx build --platform=linux/amd64 --progress=plain -t tiryoh/ros2-desktop-vnc:humble-amd64 .
# using "docker buildx" (arm64)
cd humble && docker buildx build --platform=linux/arm64 --progress=plain -t tiryoh/ros2-desktop-vnc:humble-arm64 .
```

* iron
```sh
# using "docker build"
cd iron && docker build -t tiryoh/ros2-desktop-vnc:iron .
# using "docker buildx" (amd64)
cd iron && docker buildx build --platform=linux/amd64 --progress=plain -t tiryoh/ros2-desktop-vnc:iron-amd64 .
# using "docker buildx" (arm64)
cd iron && docker buildx build --platform=linux/arm64 --progress=plain -t tiryoh/ros2-desktop-vnc:iron-arm64 .
```

* jazzy
```sh
# using "docker build"
cd jazzy && docker build -t tiryoh/ros2-desktop-vnc:jazzy .
# using "docker buildx" (amd64)
cd jazzy && docker buildx build --platform=linux/amd64 --progress=plain -t tiryoh/ros2-desktop-vnc:jazzy-amd64 .
# using "docker buildx" (arm64)
cd jazzy && docker buildx build --platform=linux/arm64 --progress=plain -t tiryoh/ros2-desktop-vnc:jazzy-arm64 .
```

* lyrical
```sh
# using "docker build"
cd lyrical && docker build -t tiryoh/ros2-desktop-vnc:lyrical .
# using "docker buildx" (amd64)
cd lyrical && docker buildx build --platform=linux/amd64 --progress=plain -t tiryoh/ros2-desktop-vnc:lyrical-amd64 .
# using "docker buildx" (arm64)
cd lyrical && docker buildx build --platform=linux/arm64 --progress=plain -t tiryoh/ros2-desktop-vnc:lyrical-arm64 .
```

* rolling
```sh
# using "docker build"
cd rolling && docker build -t tiryoh/ros2-desktop-vnc:rolling .
# using "docker buildx" (amd64)
cd rolling && docker buildx build --platform=linux/amd64 --progress=plain -t tiryoh/ros2-desktop-vnc:rolling-amd64 .
# using "docker buildx" (arm64)
cd rolling && docker buildx build --platform=linux/arm64 --progress=plain -t tiryoh/ros2-desktop-vnc:rolling-arm64 .
```

<details>
<summary>Deprecated distros (dashing, eloquent, foxy, galactic)</summary>

* dashing (deprecated)
```sh
cd dashing && docker build -t tiryoh/ros2-desktop-vnc:dashing .
```

* eloquent (deprecated)
```sh
cd eloquent && docker build -t tiryoh/ros2-desktop-vnc:eloquent .
```

* foxy (deprecated)
```sh
cd foxy && docker build -t tiryoh/ros2-desktop-vnc:foxy .
```

* galactic (deprecated)
```sh
cd galactic && docker build -t tiryoh/ros2-desktop-vnc:galactic .
```

</details>

## Docker tags on hub.docker.com

* [`foxy`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=foxy) which is based on [`foxy/Dockerfile`](./foxy/Dockerfile)
* [`humble`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=humble), [`latest`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=latest) which is based on [`humble/Dockerfile`](./humble/Dockerfile)
* [`iron`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=iron) which is based on [`iron/Dockerfile`](./iron/Dockerfile)
* [`jazzy`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=jazzy) which is based on [`jazzy/Dockerfile`](./jazzy/Dockerfile)
* [`lyrical`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=lyrical) which is based on [`lyrical/Dockerfile`](./lyrical/Dockerfile)
* [`rolling`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=rolling) which is based on [`rolling/Dockerfile`](./rolling/Dockerfile)

<details>
<summary>Deprecated tags (dashing, eloquent, galactic)</summary>

* ~~[`dashing`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=dashing) which is based on [`dashing/Dockerfile`](./dashing/Dockerfile)~~ deprecated
* ~~[`eloquent`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=eloquent) which is based on [`eloquent/Dockerfile`](./eloquent/Dockerfile)~~ deprecated
* ~~[`galactic`](https://hub.docker.com/r/tiryoh/ros2-desktop-vnc/tags?page=1&name=galactic) which is based on [`galactic/Dockerfile`](./galactic/Dockerfile)~~ deprecated

</details>

Docker tags and build logs are listed on this page.  
https://github.com/Tiryoh/docker-ros2-desktop-vnc/wiki

## Alternatives and origins

### Alternative

* [atinfinity/nvidia-egl-desktop-ros2](https://github.com/atinfinity/nvidia-egl-desktop-ros2)  
  ROS 2 on a KDE Plasma desktop with NVIDIA GPU support, accessible via VNC or [Selkies](https://github.com/selkies-project/selkies-gstreamer) (full desktop streaming with WebRTC). For users who need GPU acceleration.

### Based on

* [fcwu/docker-ubuntu-vnc-desktop](https://github.com/fcwu/docker-ubuntu-vnc-desktop)  
  Ubuntu LXDE/LXQt desktop accessible via a web VNC interface (`dorowu/ubuntu-desktop-lxde-vnc`). The deprecated `dashing`, `eloquent`, and `galactic` Dockerfiles use this image as their base.
* [AtsushiSaito/docker-ubuntu-sweb](https://github.com/AtsushiSaito/docker-ubuntu-sweb)  
  Ubuntu MATE desktop accessible via noVNC. The other Dockerfiles (`foxy`, `humble`, `iron`, `jazzy`, `kilted`, `lyrical`, and `rolling`) are derived from this project and have since been maintained independently.
* [atinfinity/docker-ubuntu-sweb](https://github.com/atinfinity/docker-ubuntu-sweb)  
  A fork of AtsushiSaito/docker-ubuntu-sweb. The TigerVNC startup workaround for Ubuntu 26.04 in the `lyrical` Dockerfile is based on this fork.

See [Acknowledgements](#acknowledgements) for license information.

## License

This repository is released under the Apache License 2.0, see [LICENSE](./LICENSE).  
Unless attributed otherwise, everything in this repository is under the Apache License 2.0.

```
Copyright 2020-2026 Tiryoh <tiryoh@gmail.com>

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
```

### Acknowledgements

* This Dockerfile is based on [AtsushiSaito/docker-ubuntu-sweb](https://github.com/AtsushiSaito/docker-ubuntu-sweb), licensed under the [Apache License 2.0](https://github.com/AtsushiSaito/docker-ubuntu-sweb/blob/5e7ba8571d2f4d1e4fca0c1527d090c20f7f5e90/LICENSE).
* This Dockerfile is based on [fcwu/docker-ubuntu-vnc-desktop](https://github.com/fcwu/docker-ubuntu-vnc-desktop), licensed under the [Apache License 2.0](https://github.com/fcwu/docker-ubuntu-vnc-desktop/blob/60f9ae18e71e9fabbfb23f67b212e64ab72c206e/LICENSE).
* The TigerVNC startup workaround in the `lyrical` Dockerfile is based on [atinfinity/docker-ubuntu-sweb](https://github.com/atinfinity/docker-ubuntu-sweb), licensed under the [Apache License 2.0](https://github.com/atinfinity/docker-ubuntu-sweb/blob/bd3ab0aee533f2c6d12d19050a434f62c6c2334e/LICENSE).

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=Tiryoh/docker-ros2-desktop-vnc,Tiryoh/docker-ros-desktop-vnc&type=Date)](https://star-history.com/#Tiryoh/docker-ros2-desktop-vnc&Tiryoh/docker-ros-desktop-vnc&Date)
