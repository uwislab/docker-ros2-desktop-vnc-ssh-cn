# 命令行版 ROS 2 教学镜像（`<distro>-cli`）设计

日期：2026-12-15
状态：待批准

## 1. 背景与动机

本仓库现在的镜像都是「桌面版」：`ubuntu-mate-desktop` + TigerVNC + noVNC + Firefox + VSCodium，
每人 3–4 GB 内存，服务器还要做图像转码。`开展教学的方法.md` 给出了 20 人 ROS 2 实验的最低负载方案：

- 服务器只跑**命令行容器**（ROS 2 + SSH + 编译链），不做任何渲染。
- 学生用 VS Code Remote-SSH 进容器写代码、`colcon build`、跑节点。
- RViz 与 Gazebo 全部装在**学生笔记本**（同发行版），通过 DDS 直连容器。

本设计负责其中唯一缺失的一块：在本仓库新增**命令行版镜像**，并接入正式流水线（构建、扫描、发布、README）。

资源目标按老师明确要求排序：**内存第一、CPU 第二、磁盘可以多用**。
这个排序决定了下面若干反直觉的选择（见 §5）。

### 1.1 已拍板的上游决定（不是本设计的新主张）

- **Gazebo / 一切显示与渲染都在学生本机**。老师原话：「容器要最少的内存与 CPU 消耗。能放在学生本机的，都放在学生本机。」
  因此 `开展教学的方法.md` §5「容器内以无头模式运行 `gz sim -s`」以及 §7 第 1 条「Gazebo 放服务器还是学生本机（待确认）」
  **已被本设计取代/解决**：服务器容器不跑仿真、不装 `ros-gz*`。§5.1 的 `nav2-bringup` 黑名单论证依赖这一点。
- **进正式流水线并提交**（不是课程内部私有构建）。
- **只做仍在维护的发行版**，不碰 EOL 目录。

## 2. 目标与非目标

**目标**

- 每个仍在维护、且 **Nav2/SLAM/MoveIt 有 apt 二进制**的 ROS 2 发行版一个命令行镜像：`humble` / `jazzy` / `lyrical`。
  `rolling` 本期排除，理由见 §9.4（实测：Rolling 不发 nav2/slam_toolbox/moveit 二进制）。
- 空闲内存尽可能低；容器不常驻任何图形、渲染、转码进程。
- 学生在容器内可以完整地完成：写代码、`colcon build`、`ros2 run/launch`、`rosbag2`、跑 Nav2/SLAM/MoveIt 的**服务器端节点**。
- 与桌面版同等公民地位：`test-*.yml` + `deploy-*.yml` + `docker-bake.hcl` + dependabot + README，一次做齐（AGENTS.md 要求）。

**非目标**

- 不做 GUI：不装 MATE / TigerVNC / noVNC / websockify / Firefox / VSCodium / `rviz2` / `x11*`。
- 不在服务器跑仿真：不装 `ros-gz*` / Gazebo Classic（仿真在学生本机）。
- 不做 `--security-opt seccomp` 相关的图形问题处理（无 GUI 即无此问题）。
- 不改任何既有 EOL 目录（`dashing*` `eloquent` `foxy` `galactic*` `iron` `kilted`）。
- 不追求最小磁盘：为省磁盘而删静态库会废掉容器内编译器（§5.3），明确放弃。
- 不做 ros-bridge / web 接口 / Jupyter。

## 3. 实测依据（2026-12-14，全部在一性容器上实测，已清理）

磁盘为 `/usr + /opt` 的 `du`；运行时为容器内进程 RSS / `/proc` CPU 时间差。

### 3.1 磁盘增量（MB）

| 步骤 | humble (jammy) | jazzy (noble) | lyrical (resolute) |
| --- | --- | --- | --- |
| `ros:<d>-ros-base` 裸 | 799 | 927 | 1061 |
| + 编译链（build-essential/cmake/colcon/rosdep/vcstool/ccache/git/vim/nano） | **+41** | +41 | +41 |
| + Nav2 服务器包（显式清单，§4.2） | **+1074** | +1550 | +1811 |
| + `slam-toolbox` | +603 | +463 | +1294 |
| + MoveIt 服务器子集（已含 nav2 时） | **+94** | 未测 | 未测 |
| 合计 | ≈ 2517 | ≈ 2981 | ≈ 4207 |

`rolling` 不在实测范围内（本期撤下，见 §9.4）。

成品镜像总大小（CI 的 `docker image ls`，linux/amd64）：`humble-cli` **2.61 GB**、`jazzy-cli` **3.09 GB**、
`lyrical-cli` **4.38 GB**（PR #3 的 test 工作流日志）。这三个数与本节 `du`（`/usr` + `/opt`）的独立实测
（2517 / 2981 / 4207 MB）吻合，因此采用 CI 口径。
同一批镜像在本机（docker classic overlay2 存储）报的是 3.66 GB / 6.1 GB，偏大且无本地 jazzy 记录；
两处不一致的成因没有查，但取与 `du` 相互印证的那一组。

### 3.2 运行时

| 场景 | RSS | CPU |
| --- | --- | --- |
| 空容器（仅 ros2 daemon + sshd 预期） | 全部进程 68 MB | ≈ 0 |
| Nav2 全栈（composition 单进程，costmap 循环运行，无传感器数据） | **97 MB** | **3.0% 单核** |
| `sync_slam_toolbox_node` 空闲 | **34 MB** | ≈ 0 |
| `move_group`（panda） | 未测成（见 §7），文献值 250–450 MB，**未验证** | — |
| **`humble-cli` 成品镜像空闲**（tini + 一个空闲 sshd，`docker stats`） | **2.5 MiB**（`sshd` 自身 RSS 9 MB） | 0.00% |
| **`humble-cli` 里 `ros2 run nav2_planner planner_server`** | **26 MB** | 空闲≈0（等 lifecycle 激活） |
| `lyrical-cli` 里 `planner_server` 被 `lifecycle_manager` 激活后（costmap 循环运行） | **57 MB** | 未单独计时（costmap 在空转，等 `map` 坐标系） |

结论：**装了包不跑 = 只占磁盘，零内存零 CPU**。`--memory` 应按「这节课同时跑什么」定，而不是按装了哪些包定。
成品镜像空闲只有 2.5 MiB（`开展教学的方法.md` 的 250–400 MB/人 估算因此非常保守，20 人真正的心跳成本几乎全在
「同时在跑什么」上；该文档的预算值仍然安全，不必下调）。

## 4. 镜像内容

### 4.1 基础与安装方式

- `FROM ubuntu:<codename>-<YYYYMMDD>`（AGENTS.md：禁用浮动 tag）。codename 与同 distro 的桌面版一致：
  humble→`jammy`，jazzy→`noble`，lyrical→`resolute`（`rolling-cli` 本期不做，见 §9.4）。
  顺带留下的事实（给以后加 rolling 的人）：`ros-rolling-*` 只发在 **noble**（resolute 上是 0 个包），
  所以将来加 `rolling-cli` 时基底用 noble，不要"顺手"改 resolute。
- **快照 tag 取实现时该 codename 的最新可用日期**，不逐字复制桌面版里的旧 pin
  （桌面 `rolling/Dockerfile` 停在 `noble-20251013`，那是 dependabot 尚未跟上的旧值）。后续更新交给 dependabot。
- ROS 安装统一用 `lyrical/Dockerfile` 已采用的方式：`ARG ROS_APT_SOURCE_VERSION=1.3.0` + `ros2-apt-source_*.deb`
  （不再用桌面版旧的 `curl ros.key` 写法）。
- `apt-get install -y --no-install-recommends ros-<distro>-ros-base` 作为 ROS 起点（等价官方 ros-base）。
- 一律 `--no-install-recommends`；每层 `apt-get clean && rm -rf /var/lib/apt/lists/*`。
- 收尾只删 `/usr/share/doc/*` 与 `/usr/share/man`（实测省 147–170 MB，零风险）。**不删 `*.a`**（§5.3）。

### 4.2 apt 包清单

按「服务器端真的会跑的进程」取包。清单在 3 个目录里逐字相同，只有 `${ROS_DISTRO}` 不同。

- **SSH / 运行时**：`openssh-server` `tini` `sudo` `locales` `bash-completion` `tzdata` `curl` `wget` `git` `vim` `nano` `less` `procps`
  （执行期对齐实现：`ca-certificates` 由 ubuntu 基底自带，`gnupg2`/`lsb-release` 是旧 `curl ros.key` 路线的遗留 ——
  本方案用 `ros-apt-source` 且用 `. /etc/os-release` 取代号，两者都不需要，故未装。`less`/`procps` 是为了学生在容器里
  能 `ps`/翻页看日志才加的，非必需。）
- **编译链**：`build-essential` `cmake` `ccache` `python3-pip` `python3-setuptools` `python3-argcomplete` `python3-colcon-common-extensions` `python3-rosdep` `python3-vcstool`
- **DDS 运维**：无需额外包——`ros-<d>-ros-base` 自带 Fast DDS CLI（`fastdds`、`fast-discovery-server`、`ros-discovery` 三个都在），
  Discovery Server 直接可用（不自动启动）。注：`ros-<d>-fastdds` 这个包名不存在（humble 上对应 `ros-<d>-fastrtps`），实测确认后不引入。
  **起服务的命令行按 distro 不同，实测（`-r` 是错的，两边都是 `-p`）**：
  - humble（Fast DDS 2.x）：`fast-discovery-server -i 0 -l 0.0.0.0 -p 11811`（实测 `### Server is running ###`）
  - jazzy/lyrical（Fast DDS 3.x）：`ros-discovery -l 0.0.0.0 -p 11811`（实测 `#### Server started ####`；`ros-discovery listen ...` 会报 Unknown arguments）
  **客户端可见性也按代不同（这是会吃掉一节课的坑，全部实测）**：
  - jazzy/lyrical：客户端除 `ROS_DISCOVERY_SERVER=<ip>:11811` 外**必须**再加 `ROS_SUPER_CLIENT=true`，
    否则 `ros2 topic list` 只能看到自己的 `/parameter_events` `/rosout`，看不到别人的 `/chatter`（RViz 的话题列表同理是空的）。
  - humble：普通 client 同样看不到远端话题；`ROS_DISCOVERY_SERVER="SUPER_CLIENT@<ip>:11811"` 与 `ROS_SUPER_CLIENT=true`
    在 humble 的 Fast DDS 2.x 上实测**都无效**（不是报错，是静默看不见）。剩下的路子是 XML profile 里把 participant 角色设成
    `SUPER_CLIENT`（**未验证**）。所以 humble 班不要用 Discovery Server，改用下面的静态单播：
    `ROS_AUTOMATIC_DISCOVERY_RANGE=OFF` + `ROS_STATIC_PEERS=<对端IP>`，实测 `ros2 topic list` 能列出 `/chatter` 且 `ros2 topic echo` 收到数据。
- **Nav2 服务器**（显式清单，逐个存在性已在 jazzy/lyrical/humble 上核对）：
  `nav2-common` `nav2-core` `nav2-msgs` `nav2-util` `nav2-costmap-2d` `nav2-map-server` `nav2-amcl`
  `nav2-planner` `nav2-navfn-planner` `nav2-controller` `nav2-dwb-controller` `nav2-mppi-controller`
  `nav2-regulated-pure-pursuit-controller` `nav2-bt-navigator` `nav2-behaviors` `nav2-smoother`
  `nav2-velocity-smoother` `nav2-waypoint-follower` `nav2-lifecycle-manager` `nav2-collision-monitor`
  （包名前缀统一 `ros-<d>-`。`amcl` 这个短名在三个发行版都不存在，必须用 `nav2-amcl`。）
- **SLAM**：`ros-<d>-slam-toolbox`
- **MoveIt 服务器端子集**：`moveit-core` `moveit-ros-planning` `moveit-ros-move-group` `moveit-ros-perception` `moveit-configs-utils` `moveit-msgs`
- **机器人侧小工具**：`xacro` `joint-state-publisher` `twist-stamper`（ROS 2 里包名是 `twist_stamper`，没有 `twist-stamp`）

**明确不装（黑名单，写进 Dockerfile 注释）**：
`ros-<d>-nav2-bringup`、`navigation2`（元包，内含 bringup）、`moveit2` 元包、`moveit-ros-visualization`、
`moveit-visual-tools`、`moveit-setup-assistant`、`ros-<d>-rviz2`、`ros-gz*`、`nav2-loopback-sim`、
`nav2-minimal-tb3-sim` / `tb4-sim`、`teleop-twist-keyboard` 之外的 GUI 遥操作包。

不带 `nav2_bringup` 的后果与对策：镜像里既没有官方 `bringup_launch.py`，也没有 `nav2_params.yaml` 和地图；
而且实测确认 `ros-<d>-nav2-planner` 之类的包**不带 launch 文件**（`share/nav2_planner/launch/` 不存在），
只能 `ros2 run nav2_planner planner_server` + `ros2 run nav2_lifecycle_manager lifecycle_manager`（实测可起来，26 MB RSS，
等待 lifecycle 激活）。因此**课程工作区必须自带一份 bringup launch + 参数文件**（不属本设计范围，
README 里说明这一点）。

### 4.3 中文支持

`locales` + `locale-gen zh_CN.UTF-8`，默认 `LANG=C.UTF-8`，`update-locale` 写好 zh_CN 备用。
**不装 `fonts-noto-cjk`、不装 ibus**：镜像内无 X，中文输入与显示由学生本机的 VS Code / RViz 承担。

## 5. 三个必须继承的设计约束（实测踩出来的坑）

### 5.1 `nav2-bringup` 绝不能装

`ros-<d>-nav2-bringup` 硬依赖 `ros-<d>-slam-toolbox`；在 jazzy/lyrical 上还硬依赖
`ros-gz-sim` + `ros-gz-bridge` + `nav2-minimal-tb3-sim`/`tb4-sim`（lyrical 上闭包 **1094 个包**，
jazzy 956）。装上它 = 把 Gazebo 塞回服务器 = 直接违背「仿真放学生本机」的决定。

### 5.2 `slam_toolbox` 的脏是硬依赖，绕不开，只能接受

`ros-<d>-slam-toolbox` 直接 `Depends` 了 `rviz-common` / `rviz-default-plugins` / `rviz-rendering` /
`rviz-ogre-vendor` / `interactive-markers` **以及** `libboost-all-dev` `libceres-dev` `libeigen3-dev`
`liblapack-dev` `libsuitesparse-dev` `libtbb-dev`。因此 gcc/g++/gfortran、`libllvm15`(112 MB)、
`libvtk9`(104 MB)、`libicu-dev`(45 MB) 全部被拖进来，`--no-install-recommends` 无效（都是硬 Depends）。
注意：拖进来的是 rviz 的**库**，不是 `rviz2` 可执行包——镜像里没有 `rviz2` 命令，也起不了窗口。
磁盘代价（humble +603 MB / lyrical +1294 MB）按 §1 的资源排序被判定为可接受。

### 5.3 禁止删静态库

`find /usr/lib -name '*.a' -delete` 可省 372–415 MB 磁盘，但同时删掉 `libc_nonshared.a` 与 `libgcc.a`，
实测之后容器内连 CMake 的 `testCCompiler` 都链接失败，`g++ -lboost_system` 也失败。
「学生进容器编译」是这个镜像存在的理由，**省磁盘换不掉编译器**。
即便排除 `/usr/lib/gcc/*`，`libc_nonshared.a` 仍然必需 → 判定收益不值风险，写进设计禁止项。

### 5.4 `-dev` 依赖树不做多阶段剥离

多阶段 + 文件过滤能省 ~400–500 MB 磁盘，但运行时收益为零、且在 4 个发行版 × 2 架构上要长期维护剔除清单。
判定为不值得（按 §1 排序）。列为将来的独立优化，非本期范围。

## 6. 目录、tag 与流水线接入

### 6.1 命名（关键决策）

新目录：`humble-cli/` `jazzy-cli/` `lyrical-cli/`，各含 `Dockerfile` + `entrypoint.sh`。
镜像 tag：`<distro>-cli`，例如 `tiryoh/ros2-desktop-vnc:humble-cli`。

这样命名的理由是**零改动复用两个 composite action**：
`.github/actions/test/action.yml` 与 `deploy/action.yml` 都直接把 `inputs.ros-distro` 当构建 context 目录和 tag
（`context: ${{ inputs.ros-distro }}`、`type=raw,value=${{ inputs.ros-distro }}`），
所以 `ros-distro: humble-cli` 原样可用——不需要给共享 action 加新输入，上游 review 面最小。
tag 里不能带 `/`，所以不能用 `cli/humble` 这种目录布局。

### 6.2 需要新增/修改的文件（AGENTS.md 清单）

| 文件 | 动作 |
| --- | --- |
| `humble-cli/Dockerfile`、`entrypoint.sh` | 新增 ×3（humble/jazzy/lyrical） |
| `.github/workflows/test-<d>-cli.yml` | 新增 ×3：PR 上 `paths: ["<d>-cli/**", ...]`，matrix `amd64`(ubuntu-24.04) + `arm64`(ubuntu-24.04-arm)，调 `./.github/actions/test` 传 `ros-distro: <d>-cli` |
| `.github/workflows/deploy-<d>-cli.yml` | 新增 ×3：`push: master` + `paths` + 每周 schedule + `workflow_dispatch`，`latest: false`（`latest` 只能留给桌面版） |
| `docker-bake.hcl` | 新增 4 个 target：`context = "<d>-cli"`、`tags = ["${REGISTRY_PREFIX}:<d>-cli"]`、`platforms = amd64+arm64`；**不加进 `group "default"`**（默认组保持只出桌面版，避免有人 `docker bake` 一次多花 4 倍时间） |
| `.github/dependabot.yml` | `docker` ecosystem 的 `directories` 增加 `/humble-cli` `/jazzy-cli` `/lyrical-cli` |
| `README.md` | 新增命令行版章节（§8）+ CI 徽章表增加 4 行 deploy 徽章 |
| `.github/workflows/update-ros-apt-source.yml` | 若该 workflow 按目录清单批量 bump `ROS_APT_SOURCE_VERSION`，把 4 个新目录加进它的扫描/PR 范围 |

### 6.3 entrypoint 行为（`<d>-cli/entrypoint.sh`）

不引入 supervisor。`exec /usr/bin/tini -- /usr/sbin/sshd -D -e` 一条前台进程。

1. 建用户：沿用桌面版环境变量 `USER` / `PASSWORD`（默认 `ubuntu` / `ubuntu`），
   `useradd --create-home --shell /bin/bash --user-group --groups adm,sudo` + `NOPASSWD sudoers`（与桌面版一致）。
2. **`PermitRootLogin no`**（`开展教学的方法.md` §3 要求；桌面版 fork 里的 `root:ubuntu` + `PermitRootLogin yes` 不继承）。
   口令由 `PASSWORD` 注入，`UsePAM yes`（沿用发行版默认，不学桌面版 fork 改成 `no`）。
3. 主机密钥：镜像内**不预置**。`/etc/ssh/ssh_host_*_key` 缺失时 `ssh-keygen -A`，
   这样每个学生的容器首次启动有自己的 host key（数据卷挂载 `$HOME`，主机密钥留在容器 fs 内，容器重建会换 key —— 已知行为，README 写明）。
4. `$HOME` 完全交给数据卷：不做任何依赖镜像内 `$HOME` 内容的动作；首次启动写 `.bashrc`
   （`source /opt/ros/<d>/setup.bash`、`ccache` 目录 `$HOME/.ccache`、可选 `ROS_DOMAIN_ID` / `ROS_DISCOVERY_SERVER` 透传）。
5. `rosdep`：镜像构建期 `rosdep init` + `rosdep update`；entrypoint 只把 `$HOME/.ros/rosdep` 属主改给学生用户（同桌面版做法）。
6. 启动横幅打印：发行版、`ssh -p <port> ubuntu@<host>` 示例、建议的 `--memory`/`--cpus`、以及「RViz/Gazebo 请在学生本机跑」一行提示。
7. `EXPOSE 22`，`ENV USER=ubuntu`。不暴露 80/6080，不再有 seccomp 提示。

### 6.4 容器运行参数建议（写进 README，不是镜像内强制）

| 课程场景 | 建议 |
| --- | --- |
| 写代码 / DDS / rosbag | `--memory=1g --cpus=2` |
| Nav2 + slam_toolbox 同跑 | `--memory=2g --cpus=2` |
| MoveIt（move_group + 控制器） | `--memory=3g --cpus=2` |

依据：§3.2（Nav2 97 MB、slam 34 MB）与编译峰值；1 GB 的限制会被学生 `colcon build` 中大型包时的 gcc 峰值顶穿，
所以 20 人编译型实验从 1 g 起步不安全。`ccache` 已内置以削 CPU。
端口/`ROS_DOMAIN_ID` 按学号错开由外部脚本负责，不在本期范围。

## 7. 验证方式

流水线内自动：`test-<d>-cli.yml` 与桌面版同构（buildx 单架构构建 + Trivy CRITICAL/HIGH SARIF）。
现有 test action **不做运行期冒烟测试**，本期也不加（要跑得改共享 action 并在 action 内删镜像前插步骤，收益不值）。

因此每个 distro 必须做一次人工验证（PR 描述里贴结果）：

1. `docker buildx build --platform=linux/amd64 -t cli-test:<d> ./<d>-cli`
2. `docker run -d -p 127.0.0.1:6022:22 -v cli-home:/home/ubuntu --memory=2g cli-test:<d>`
3. `ssh -p 6022 ubuntu@127.0.0.1` → `printenv ROS_DISTRO`、`ros2 pkg prefix nav2_planner`、`ros2 pkg prefix slam_toolbox`、
   `ros2 pkg prefix move_group`（存在性）、`ccache -s`、`locale -a | grep zh_CN`
4. 编译冒烟：`colcon build` 一个 `rclcpp` 最小包（验证 §5.3 之后编译器仍可用）
5. 运行冒烟：`ros2 launch nav2_planner planner_launch.py` 或 §4.2 末尾的逐节点方式，`ps -o rss` 记录 RSS
6. 空闲资源：`docker stats --no-stream` 记录 RSS（期望与 §3.2 同数量级）
7. arm64：本地或 CI 上确认能构建成功（不要求跑）

## 8. README 章节要点

- 一句定位：命令行版给「服务器只跑节点、显示在学生本机」的教学部署；桌面版继续是默认推荐。
- `docker run` 示例（含 `-p`、`--memory`、`--cpus`、`-v` 数据卷），SSH 登录示例。
- 一张与桌面版的对照表：镜像大小 / 空闲内存 / 有无图形 / 适用场景。
- 明确列出**没有**的东西（rviz2、Gazebo、nav2_bringup、VSCodium）以及为什么；指向学生本机侧配置。
- 说明 `:latest` 只属于桌面版，CLI 版必须写 `<distro>-cli`。
- 指向 `开展教学的方法.md`（若该文档被纳入版本管理）。

## 9. 开放问题 → 已由老师授权我代定（2026-12-15）

老师原话：「帮我选择，继续做完。」以下为代定结论。

1. **`开展教学的方法.md` 入库，但单独一个 commit**（含 §3 的 `ros2-cli:<distro>` → `<distro>-cli` 与 §5/§7 按 §1.1 的同步修正）。
   好处：上游若不想收这份中文教学文档，可以只摘掉这一笔而不影响镜像与流水线。README 的引用行随该 commit 一起存在/消失。
2. **发布目标与授权**：与桌面版**完全同构**——`docker.io/tiryoh/ros2-desktop-vnc` + `ghcr.io/<owner>/ros2-desktop-vnc`，
   保留每周 schedule，`latest: false`。理由：现有共享 action 零改动可用；fork 的每周 deploy 已在同一路径上成功运行；
   上游 review 面最小。
   提交方式：在 `origin`（`uwislab` fork）上开分支并开 PR 到 fork 的 `master`；是否改投上游由老师决定，
   不擅自向 `Tiryoh/docker-ros2-desktop-vnc` 发起公开 PR。
3. **GitHub wiki**：由我用 `gh` 建 `humble-cli.md` `jazzy-cli.md` `lyrical-cli.md` 三页，
   每页含 `add <distro>-cli msg after this line` 标记行，格式对齐现有 `<distro>.md`。
   必须在合并后、第一次 `deploy-<d>-cli` 运行之前存在，否则 deploy 的最后一步（Update wiki）会失败。
4. **`rolling` 本期撤下**（推翻本条原判断，执行期实测证据如下）。
   实测：`ros-rolling-*` 在 resolute 上是 0 个包、在 noble 上有 2150 个，但 `ros-rolling-nav2-*`、
   `ros-rolling-slam-toolbox`、`ros-rolling-moveit-core`、`ros-rolling-moveit-ros-*`、`amcl` 全都不发
   （只有 `nav2-minimal-tb3-sim`/`tb4-sim`）。桌面 `rolling/` 每周构建之所以绿，是因为它只装
   `ros-rolling-desktop`。一个缺 Nav2/SLAM/MoveIt 的 `rolling-cli` 会在课上让学生中途抓瞎，
   也与"一个 distro 一个全功能镜像"的模型冲突 → 本期做 `humble/jazzy/lyrical` 三个；
   Nav2 恢复给 Rolling 出二进制后，用一个小 PR 加上（基底 noble）。

## 10. 我替你做的主张（不是你定的，可推翻）

- 目录/tag 用 `<distro>-cli`，复用 `:humble-cli` 这类 tag，不动共享 action。
- distro 集合取 `humble/jazzy/lyrical/rolling`；按 AGENTS.md 把 `kilted`、`iron` 视为停维，不做 `kilted-cli`。
- 一个 distro 一个镜像（不拆 `:cli` / `:cli-nav`）：拆档只省磁盘，运行时一分不省，却让「镜像 tag ↔ 课程内容」多一根必须对齐的绳子。
- 架构与桌面版一致：`amd64 + arm64`（CI 时间约翻倍，但保持与仓库现状同构）。
- 装 `nav2-amcl` 而不是短名 `amcl`；不装 `nav2-loopback-sim`。
- MoveIt 只装服务器端 6 个包；实测其在 nav2 已装的前提下只多 **94 MB**。
- 学生用户进 `sudo` 组且 `NOPASSWD`（与桌面版 entrypoint 一致；容器即沙箱边界）。
- 不装 `fonts-noto-cjk` 与 ibus，只做 `zh_CN.UTF-8` locale。
- `docker-bake.hcl` 的新 target 不加入 `group "default"`。
- 新目录的 Ubuntu 快照取实现时最新可用日期而不是抄桌面版的旧 pin。
- ~~`rolling` 进集合~~ → 执行期撤下，见 §9.4。

## 11. 实现时自决的细节（不必回头问）

- **entrypoint 幂等**：数据卷里 `$HOME` 已存在（容器重建）时，`useradd` 会失败——需先 `id -u "$USER"` 判断，
  已存在则只确保口令与属主，不重复建号。`chpasswd` 每次启动都跑，保证换口令生效。
- **包名以 CI 为准**：§4.2 的 Nav2/MoveIt 清单在 humble/jazzy/lyrical 上做过存在性核对，`rolling` 未核对；
  首个 CI 失败即按 `apt-cache policy` 的实际结果增删，但**不得**用装 `navigation2`/`nav2-bringup` 元包的方式"修好"。
- **不要删 `ros-<d>-ros-workspace`**：apt 的引导包，删了会破坏 apt 状态。
- **rosbag2**：`ros-base` 已含默认顺序插件与 `--compression zstd` 所需依赖，先不额外装；
  验证步骤里若发现 `ros2 bag record` 某插件缺失再补，属可后补项。
- `rosdep update` 在构建期执行会把快照烘焙进镜像（与桌面版现状一致）；不要为了"新鲜度"改成运行期联网。
- 4 个新目录的 `Dockerfile` 头部保留与桌面版一致的 Apache-2.0 头注释与 `LABEL maintainer`，
  便于上游 review；`SHELL ["/bin/bash", "-c"]` 与桌面版一致（`lsb_release`/`. /etc/os-release` 需要 bash）。

