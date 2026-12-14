# 命令行版 ROS 2 教学镜像（`<distro>-cli`）实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在本仓库新增 3 个命令行版 ROS 2 教学镜像目录（`humble-cli` `jazzy-cli` `lyrical-cli`），并接入 test/deploy 工作流、docker-bake、dependabot 与 README。

> **执行期变更（2026-12-15，Task 3）**：`rolling-cli` 撤下——实测 Rolling 不发 `nav2-*`/`slam-toolbox`/`moveit-core` 等 apt 二进制
> （见 spec §9.4）。下文凡列 4 个 distro 处一律按 3 个执行。

**Architecture:** 每个 distro 一个目录，`ros-<d>-ros-base` 起点 + `openssh-server` + 编译链 + Nav2/SLAM/MoveIt 的服务器端包，无任何图形栈；容器只用 `tini → sshd -D` 一条前台进程。目录名与镜像 tag 同为 `<distro>-cli`，从而 `.github/actions/{test,deploy}` 两个共享 composite action **零改动**复用（它们把 `inputs.ros-distro` 直接当构建 context 目录和 tag）。

**Tech Stack:** Docker/BuildKit、GitHub Actions（docker/build-push-action、metadata-action、trivy-action）、docker buildx bake、dependabot、bash。

**Spec:** `docs/superpowers/specs/2026-12-15-ros2-cli-images-design.md`（本计划所有取值以它为准；执行时两份一起读）

## Global Constraints

- 只做 3 个发行版：`humble` `jazzy` `lyrical`（`rolling` 撤下，理由见 spec §9.4）。**不碰** EOL 目录 `dashing*` `eloquent` `foxy` `galactic*` `iron` `kilted`。
- commit / PR 标题用 Conventional Commits **且不带 scope**，描述首字母大写、英文（AGENTS.md 覆盖 conventional-commit 技能的中文要求）。例：`feat: Add command-line ROS 2 teaching images`。
- Ubuntu 基础镜像必须用带日期的快照 tag `ubuntu:<codename>-<YYYYMMDD>`，禁止 `ubuntu:jammy` 这类浮动 tag。
- ROS 安装统一用 `ARG ROS_APT_SOURCE_VERSION=1.3.0` + `ros2-apt-source` deb（照抄 `lyrical/Dockerfile:122-131` 的写法），不用旧的 `curl ros.key` 写法。
- 所有 `apt-get install` 一律带 `--no-install-recommends`；每层收尾 `apt-get clean && rm -rf /var/lib/apt/lists/*`。
- 镜像内**禁止**出现：`rviz2`、`ros-gz*`、`gazebo*`、`ubuntu-mate-desktop`、`tigervnc*`、`novnc`、`firefox`、`codium`、`libgl1-mesa-*`（若被硬依赖拖进来则记录为已知项，不视为失败，见 Step 断言）。
- **禁止**删除 `*.a` 静态库（会删掉 `libc_nonshared.a`/`libgcc.a`，废掉容器内编译器）。允许删 `/usr/share/doc/*` 与 `/usr/share/man`。
- deploy 工作流必须 `latest: false`；`docker-bake.hcl` 的 `group "default"` 不加新 target。
- 第三方 Action 固定到 patch 版本；`aquasecurity/trivy-action` 固定到 SHA 并在注释里写版本（照抄现有 workflow）。

## Review Focus

审阅者最该盯、而各任务测试未必覆盖到位的地方：

- **数据卷复用后的重复启动**：`-v ros2-home-s1:/home/ubuntu` 第二次启动时用户与 `$HOME` 已存在 —— entrypoint 必须幂等（不重复 `useradd`、不因此退出），口令仍按 `PASSWORD` 重设。
- **挂载遮蔽镜像内 `$HOME`**：挂卷会把镜像里预置的 `/home/ubuntu/.bashrc` 全部遮掉 —— ROS setup、`ccache` PATH、`zh_CN` 相关设置必须在**启动时**重写，不能只写在构建期 `$HOME` 里。
- **主机密钥缺失**：镜像不预置 host key；缺失时 sshd 直接拒绝启动 —— 必须 `ssh-keygen -A` 兜底，否则容器立刻退出。
- **apt 依赖漂移把 GUI 拽回来**：`nav2-bringup`/`navigation2` 元包会在 jazzy/lyrical 上拖入 `ros-gz-sim`（1094 个包）。任何"包名不存在就装元包"的修法都是错的 —— 只能逐个增删显式包名。
- **非默认 `USER`**：`USER=alice` 启动时建号/sudoers/属主都要跟着走，且 `rosdep` 属主正确。
  `USER=root` 的最终裁定是**直接退出**（原写「跳过建号但 sshd 仍可登录」已作废）：既然 `PermitRootLogin no`，
  一个起着却谁也登不进去的容器比快速失败 + 明确报错更糟。README 与 `开展教学的方法.md` 都按「会退出」写。
- **`latest` 归属**：`:latest` 只能属于桌面版；`deploy-<d>-cli.yml` 若误传 `latest: true` 会抢走桌面版的 `latest`。

---

### Task 1: 分支与设计/计划文档入库

**Files:**
- Create: `docs/superpowers/specs/2026-12-15-ros2-cli-images-design.md`（已存在，未跟踪）
- Create: `docs/superpowers/plans/2026-12-15-ros2-cli-images.md`（本文件）

- [ ] **Step 1: 建分支**

```bash
git switch -c feat/ros2-cli-images
git status --short
```
Expected: `Joined HEAD branch: feat/ros2-cli-images`（或等价），工作区只有未跟踪文档与本任务文件。

- [ ] **Step 2: 提交文档**

```bash
git add docs/superpowers/specs/2026-12-15-ros2-cli-images-design.md docs/superpowers/plans/2026-12-15-ros2-cli-images.md
git commit -m "docs: Add design and plan for command-line ROS 2 teaching images"
```
Expected: `git log --oneline -1` 显示该标题；`git show --stat HEAD` 只含两个 docs 文件。

---

### Task 2: `humble-cli/` 参考实现（Dockerfile + entrypoint）与本地验证

这是其余 3 个目录的母本；包清单以 spec §4.2 逐字为准。

**Files:**
- Create: `humble-cli/Dockerfile`
- Create: `humble-cli/entrypoint.sh`
- Test（不入库，放 `/tmp/opencode/verify_cli.sh`）

**Interfaces:**
- Consumes: spec §4.2 包清单、spec §6.3 entrypoint 行为、spec §4.1 基础镜像与 ros-apt-source 写法。
- Produces:
  - 目录内文件 `{Dockerfile, entrypoint.sh}`，构建 context 即目录本身（`COPY ./entrypoint.sh /`）。
  - `ENV ROS_DISTRO=<d>`、`ENV USER=ubuntu`、`EXPOSE 22`。
  - entrypoint 读取环境变量：`USER`（默认 `ubuntu`）、`PASSWORD`（默认 `ubuntu`）；前台进程 `sshd -D -e`；PID 1 为 `tini`。
  - 验证脚本 `/tmp/opencode/verify_cli.sh <image> <distro>` 的断言集（Task 4 复用）。

- [ ] **Step 1: 写验证脚本（先失败）**

`/tmp/opencode/verify_cli.sh <image> <distro>`，对给定镜像断言（用 `docker run --rm --entrypoint bash <image> -c '...'`）：

1. `printenv ROS_DISTRO` == `<distro>`
2. 存在：`/opt/ros/<distro>/lib/nav2_planner/planner_server`、`.../nav2_amcl/amcl`（若该 distro 为 `nav2_amcl` 则取实际路径）、`.../slam_toolbox/sync_slam_toolbox_node`、`.../moveit_ros_move_group/move_group`、`.../nav2_bringup` **不存在**
3. `command -v rviz2 gz ign` 全为空；`dpkg -l | grep -E '^i.+(rviz2|ros-gz|gazebo)'` 为空
4. `command -v cc g++ cmake colcon rosdep ccache sshd fastdds` 全非空
5. `locale -a` 含 `zh_CN.utf8`；`printenv LANG` == `C.UTF-8`
6. `sshd -T | awk '/^permitrootlogin/{print $2}'` == `no`
7. `dpkg -l | grep -cE 'ubuntu-mate-desktop|tigervnc|firefox|codium'` == `0`
8. 存在 `/usr/share/doc` 且为空目录（收尾裁剪生效）

```bash
chmod +x /tmp/opencode/verify_cli.sh
/tmp/opencode/verify_cli.sh tiryoh/ros2-desktop-vnc:humble-cli humble
```
Expected: FAIL —— 镜像不存在，`docker: No such image`。

- [ ] **Step 2: 定基础镜像快照日期**

```bash
curl -s "https://hub.docker.com/v2/repositories/library/ubuntu/tags?page_size=100&name=jammy-" \
  | python3 -c "import json,sys,re;d=json.load(sys.stdin);ts=[t['name'] for t in d['results'] if re.fullmatch(r'jammy-[0-9]{8}(\.[0-9]+)?',t['name'])];print(sorted(ts)[-1])"
```
Expected: 输出形如 `jammy-20261114.1` 的**完整 tag 名**（可能带 `.N` 重推后缀，不能截断成纯日期）；把该值写进 `FROM ubuntu:<该 tag>`（后续任务同理，取当时最新值）。

- [ ] **Step 3: 写 `humble-cli/Dockerfile`**

照 `lyrical/Dockerfile` 的头注释/LABEL/`SHELL`/`ARG TARGETPLATFORM`/`ARG TARGETARCH`/`ARG QEMU_CPU` 骨架（保留 arm64 QEMU 加速能力），然后：

- `FROM ubuntu:jammy-<Step2 日期>`，`ENV ROS_DISTRO humble`、`ENV LANG C.UTF-8`
- 层顺序与要点：
  1. `apt-get update && apt-get upgrade -y` + 收尾（同桌面版）
  2. 运行时与工具（spec §4.2 第一、二组，含 `openssh-server tini locales sudo vim nano git ccache cmake build-essential python3-*`）
  3. ros-apt-source（`ARG ROS_APT_SOURCE_VERSION=1.3.0`，写法照 `lyrical/Dockerfile:126-131`）
  4. `apt-get install -y --no-install-recommends ros-${ROS_DISTRO}-ros-base` + Nav2 服务器清单 + `ros-${ROS_DISTRO}-slam-toolbox` + MoveIt 6 包 + `xacro joint-state-publisher twist-stamper`（执行期更正：`ros-<d>-fastdds` 包名不存在、`twist-stamp` 也应为 `twist-stamper`，见 spec §4.2）（**逐个显式包名**；黑名单注释写明"不装 `nav2-bringup`/`navigation2`/`moveit2` 元包/`ros-gz*`/`rviz2`"，理由指向 spec §5.1–5.2）
  5. `rosdep init && rosdep update`（与桌面版一致；缓存落在 `/root/.ros/rosdep`，由 entrypoint 在首次启动时复制进卷，见 Step 4）
  6. `locale-gen zh_CN.UTF-8 && update-locale LANG=C.UTF-8`
  7. 收尾裁剪 `rm -rf /usr/share/doc/* /usr/share/man`（注释写明禁止删 `*.a`）
  8. `RUN rm /etc/apt/apt.conf.d/docker-clean`（与桌面版一致，保证 `apt-get` 补全可用）
  9. sshd 配置走 drop-in：`/etc/ssh/sshd_config.d/10-cli.conf` 写 `PermitRootLogin no` / `PasswordAuthentication yes` / `UsePAM yes` / `X11Forwarding no` / `PrintMotd no` / `AcceptEnv LANG LC_*`；镜像内**不**执行 `ssh-keygen -A`
  10. `COPY ./entrypoint.sh /` → `ENTRYPOINT ["/usr/bin/tini","--","/entrypoint.sh"]` → `EXPOSE 22`
- 不要 `ARG INSTALL_PACKAGE`（CLI 版只有 ros-base 一种形态，留参数是歧义）

- [ ] **Step 4: 写 `humble-cli/entrypoint.sh`**

按 spec §6.3 七条，显式实现 Review Focus 前 4 条：

```bash
USER=${USER:-ubuntu}; PASSWORD=${PASSWORD:-ubuntu}
id -u "$USER" >/dev/null 2>&1 || useradd --create-home --shell /bin/bash --user-group --groups adm,sudo "$USER"
echo "$USER:$PASSWORD" | /usr/sbin/chpasswd 2>/dev/null || true
printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$USER" > /etc/sudoers.d/90-$USER; chmod 0440 /etc/sudoers.d/90-$USER
[ -n "$(ls /etc/ssh/ssh_host_*_key 2>/dev/null)" ] || ssh-keygen -A
mkdir -p /run/sshd && chmod 0755 /run/sshd
# $HOME 可能被数据卷遮蔽：每次启动重写
grep -F "source /opt/ros/$ROS_DISTRO/setup.bash" "$HOME/.bashrc" 2>/dev/null || cat >> "$HOME/.bashrc" <<'EOF'
source /opt/ros/ROS_DISTRO_PLACEHOLDER/setup.bash
[ -d /usr/lib/ccache ] && export PATH="/usr/lib/ccache:$PATH"
export CCACHE_DIR="$HOME/.ccache"
EOF
mkdir -p "$HOME/.ccache" "$HOME/.ros"
[ -d "$HOME/.ros/rosdep" ] || { [ -d /root/.ros/rosdep ] && cp -r /root/.ros/rosdep "$HOME/.ros/rosdep"; }
chown -R "$USER:$USER" "$HOME"
[ -d /dev/snd ] && chgrp -R adm /dev/snd 2>/dev/null || true
```
（上面是必须覆盖的行为骨架；`ROS_DISTRO_PLACEHOLDER` 用 `sed` 或 heredoc 变量替换成实际值，别把占位符写进镜像。横幅按 spec §6.3 第 6 条打印，含"RViz/Gazebo 在学生本机运行"。最后 `exec /usr/sbin/sshd -D -e`。整脚本要过 `bash -n`。）

- [ ] **Step 5: 构建并跑 Step 1 的验证脚本**

```bash
docker buildx build --platform=linux/amd64 -t tiryoh/ros2-desktop-vnc:humble-cli ./humble-cli
/tmp/opencode/verify_cli.sh tiryoh/ros2-desktop-vnc:humble-cli humble
```
Expected: 构建成功；8 条断言全 PASS。若某包名在 jammy 上不存在 → 按 `apt-cache policy ros-humble-<name>` 增删**显式包名**（禁止改装元包），并在 spec §11 记录实际差异。

- [ ] **Step 6: 容器级冒烟（覆盖 Review Focus 1–3、5）**

```bash
docker volume rm cli-home >/dev/null 2>&1
docker run --rm --entrypoint bash tiryoh/ros2-desktop-vnc:humble-cli -c 'ls /etc/ssh/ssh_host_*_key' && echo "FAIL: 镜像内不该预置 host key" || echo "ok: host key 由启动时生成"
docker run -d --name cli-smoke -p 127.0.0.1:6022:22 -v cli-home:/home/ubuntu --memory=2g tiryoh/ros2-desktop-vnc:humble-cli
sleep 5; docker restart cli-smoke; sleep 5          # 数据卷复用 + 重启幂等
ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -p 6022 ubuntu@127.0.0.1 \
  'echo "$ROS_DISTRO"; colcon version-check 2>/dev/null | head -1 || colcon --help >/dev/null && echo colcon-ok'
docker exec cli-smoke bash -c 'ls /home/ubuntu/.bashrc && grep -c "source /opt/ros" /home/ubuntu/.bashrc'   # ≥1，卷遮蔽后仍重写
docker stats --no-stream --format '{{.MemUsage}}' cli-smoke                                                 # 期望 < 150 MiB
docker rm -f cli-smoke
USER=alice PASSWORD=secret docker run --rm -p 127.0.0.1:6023:22 tiryoh/ros2-desktop-vnc:humble-cli &
sleep 6; ssh -o StrictHostKeyChecking=no -p 6023 alice@127.0.0.1 'id -un'   # alice
```
Expected: 两次启动都不退出；`restart` 后容器仍 `Up`；SSH 可登录且 `colcon-ok`；`.bashrc` 行数 ≥1；空闲 RSS < 150 MiB（spec §3.2 同数量级）；非默认用户可登录。另断言：数据卷是全新卷时，`$HOME/.ros/rosdep` 非空（entrypoint 把构建期 `rosdep update` 的缓存从 `/root/.ros/rosdep` 复制进卷，学生无需联网即可 `rosdep install`）。

- [ ] **Step 7: shell 与 Dockerfile 静态检查**

```bash
bash -n humble-cli/entrypoint.sh && shellcheck humble-cli/entrypoint.sh || true
hadolint humble-cli/Dockerfile || true
```
Expected: `bash -n` 无输出；shellcheck/hadolint 若本机不存在则跳过（不为此装工具），有则修掉 error 级问题。

- [ ] **Step 8: 提交**

```bash
git add humble-cli/
git commit -m "feat: Add humble command-line ROS 2 teaching image"
```

---

### Task 3: 派生 `jazzy-cli` `lyrical-cli`

先用「包名解析 + 无 GUI 闭包」守卫脚本作为该任务的失败测试，再落文件。

**Files:**
- Create: `jazzy-cli/{Dockerfile,entrypoint.sh}`、`lyrical-cli/{Dockerfile,entrypoint.sh}`
- Test（不入库）：`/tmp/opencode/guard_names.sh <codename> <distro>`

**Interfaces:**
- Consumes: Task 2 的 `humble-cli/{Dockerfile,entrypoint.sh}`（逐字派生，只改 4 处：`FROM` codename+日期、`ENV ROS_DISTRO`、注释里的 distro 名、distro 专有差异）
- Produces: 与 Task 2 同名同接口的 3 个目录（构建 context、`ENV ROS_DISTRO`、entrypoint 环境变量、`EXPOSE 22` 完全一致）

- [ ] **Step 1: 写并运行包名守卫（先失败）**

`/tmp/opencode/guard_names.sh <codename> <distro>`：起一个 `ubuntu:<codename>-<最新>` 容器 → 装 `curl ca-certificates` → 装 `ros2-apt-source_${ROS_APT_SOURCE_VERSION}` deb → `apt-get update` → 对 Task 2 Dockerfile 里抽出的完整包清单跑 `apt-get -s --no-install-recommends install ...`，断言：
(a) `E: Unable to locate package` 出现次数为 0；
(b) `Inst` 列表里 `rviz2|ros-gz|gazebo|libgl1-mesa-dri` 命中数为 0（`libgl1-mesa-dri` 若命中，记为 spec §5.2 已知项并报告，不算失败）；
(c) 打印包数与 `After this operation` 体积。

```bash
grep -A40 '# ---- ROS 功能包' humble-cli/Dockerfile > /tmp/opencode/pkglist.txt   # 或直接把清单维护成数组
for d in "noble-<Step2 tag> jazzy" "resolute-<Step2 tag> lyrical"; do /tmp/opencode/guard_names.sh $d; done
```
Expected: 首轮允许 FAIL（某些包名在 noble/resolute 上不同）；逐个用 `apt-cache policy ros-<d>-<name>` 修正清单后重跑至 PASS，并把差异同步回 **4 个** Dockerfile（保持清单一致优先，实在不行才按 distro 条件化，并在 spec §11 记录）。

- [ ] **Step 2: 取各自最新 Ubuntu 快照日期**

```bash
for c in noble resolute; do curl -s "https://hub.docker.com/v2/repositories/library/ubuntu/tags?page_size=100&name=$c-" | python3 -c "import json,sys,re;d=json.load(sys.stdin);ts=[t['name'] for t in d['results'] if re.fullmatch(r'$c-[0-9]{8}(\.[0-9]+)?',t['name'])];print(sorted(ts)[-1])"; done
```
Expected: 两个形如 `noble-20261205`、`resolute-20261129` 的值（jammy 用 Task 2 Step 2 的值）。

- [ ] **Step 3: 生成 3 个目录**

以 `humble-cli/` 为母本复制，逐目录只改：`FROM` 行（jazzy→`noble-<tag>`，lyrical→`resolute-<tag>`）、`ENV ROS_DISTRO`、Step 1 得到的 distro 专有包名差异。`entrypoint.sh` 各份**逐字节相同**（distro 无关，运行时读 `$ROS_DISTRO`）。

- [ ] **Step 4: 三份 diff 检查（防漂移）**

```bash
for d in jazzy lyrical; do diff humble-cli/entrypoint.sh $d/entrypoint.sh || echo "DIFF $d"; done
diff <(grep -vE '^FROM|ROS_DISTRO|^# ' humble-cli/Dockerfile) <(grep -vE '^FROM|ROS_DISTRO|^# ' jazzy-cli/Dockerfile)
```
Expected: `entrypoint.sh` 无 DIFF；Dockerfile diff 只应出现 Step 1 记录的包名差异行。

- [ ] **Step 5: jazzy 本地构建 + 冒烟（lyrical 视磁盘余量，否则交给 CI）**

```bash
docker buildx build --platform=linux/amd64 -t tiryoh/ros2-desktop-vnc:jazzy-cli ./jazzy-cli
/tmp/opencode/verify_cli.sh tiryoh/ros2-desktop-vnc:jazzy-cli jazzy
docker buildx build --platform=linux/amd64 --no-cache -t tiryoh/ros2-desktop-vnc:lyrical-cli ./lyrical-cli   # 磁盘不足则跳过并在 PR 描述注明
```
Expected: jazzy 8 条断言 PASS；lyrical 构建成功（磁盘 <8 GB 空闲时可跳过，靠 `test-lyrical-cli.yml` 兜底）。构建后 `df -h /` 记录剩余空间，必要时 `docker image rm` 前一个镜像。

- [ ] **Step 6: 提交**

```bash
git add jazzy-cli lyrical-cli docs
git commit -m "feat: Add jazzy and lyrical command-line ROS 2 images"
```

---

### Task 4: 6 个 GitHub Actions 工作流

**Files:**
- Create: `.github/workflows/test-{humble,jazzy,lyrical}-cli.yml`
- Create: `.github/workflows/deploy-{humble,jazzy,lyrical}-cli.yml`

**Interfaces:**
- Consumes: `.github/actions/test/action.yml`（输入 `ros-distro`、`arch`）、`.github/actions/deploy/action.yml`（输入 `ros-distro`、`latest`、`gha-job-name`、`dockerhub-token`、`github-token`）—— **不得修改**
- Produces: `test-<d>-cli.yml` 触发路径 `<d>-cli/**`；`deploy-<d>-cli.yml` 同路径 + 每周 schedule + `workflow_dispatch`

- [ ] **Step 1: 写 3 个 test 工作流**

逐字照 `.github/workflows/test-lyrical.yml`，仅改：`name: Build and Test (Humble CLI)`、两处 `paths`（`<d>-cli/**` 与自身文件名）、matrix（`amd64`→`ubuntu-24.04`，`arm64`→`ubuntu-24.04-arm`）、`ros-distro: <d>-cli`。schedule cron 的分钟数按现有惯例错开（如 `15 2 * * 0`、`30 2 * * 0`…）。

- [ ] **Step 2: 写 3 个 deploy 工作流**

逐字照 `.github/workflows/deploy-lyrical.yml`，仅改：`name: Publish to Registry (Humble CLI)`、`paths`、`ros-distro: <d>-cli`、**`latest: false`**、schedule 分钟错开。`env`（`DOCKER_USERNAME: tiryoh`、`DOCKER_IMAGENAME: ros2-desktop-vnc`、`GIT_CONFIG_*`）保持不变。

- [ ] **Step 3: 结构与语法断言**

```bash
python3 - <<'EOF'
import glob,sys,yaml
for f in sorted(glob.glob(".github/workflows/*-cli.yml")):
    d=yaml.safe_load(open(f))
    n=f.split("/")[-1]; distro=n.replace("-cli.yml","").replace("test-","").replace("deploy-","")
    body=d["jobs"][list(d["jobs"])[0]]
    step=body["steps"][-1]["with"]
    assert step["ros-distro"]==f"{distro}-cli", (f, step)
    src=open(f).read()
    assert f"{distro}-cli/**" in src, f
    if n.startswith("deploy-"):
        assert step["latest"] is False, f
        assert "ubuntu-24.04" not in src, f          # deploy 走 buildx 多平台，不写 runner 矩阵
    print("ok", f)
EOF
```
Expected: 6 行 `ok`，无 AssertionError。

- [ ] **Step 4: 提交**

```bash
git add .github/workflows
git commit -m "ci: Add test and deploy workflows for command-line images"
```

---

### Task 5: `docker-bake.hcl` 与 `.github/dependabot.yml`

**Files:**
- Modify: `docker-bake.hcl`（新增 4 个 target；**不改** `group "default"`）
- Modify: `.github/dependabot.yml`（`docker` ecosystem 的 `directories` 增 3 项）

- [ ] **Step 1: 加 4 个 bake target**

照现有 target 格式：`target "humble-cli" { inherits = ["common"]; context = "humble-cli"; tags = ["${REGISTRY_PREFIX}:humble-cli"]; platforms = ["linux/amd64", "linux/arm64"] }`，其余 3 个同理。**不给任何 CLI target 加 `:latest`**。

- [ ] **Step 2: 验证 bake 可解析**

```bash
docker buildx bake -f docker-bake.hcl --print jazzy-cli | grep -m1 'jazzy-cli'
docker buildx bake -f docker-bake.hcl --print default | grep -c 'cli' 
```
Expected: 第一条命中 `jazzy-cli` 的 dockerfile/tags；第二条 == `0`（默认组仍只有桌面版）。

- [ ] **Step 3: dependabot 增目录**

```bash
python3 - <<'EOF'
import yaml
d=yaml.safe_load(open(".github/dependabot.yml"))
dirs=[e for e in d["updates"] if e["package-ecosystem"]=="docker"][0]["directories"]
for x in ["/humble-cli","/jazzy-cli","/lyrical-cli"]:
    assert x in dirs, x
print("ok", len(dirs))
EOF
```
Expected: `ok 8`（原 5 + 新 3），无 AssertionError。

- [ ] **Step 3.5: 确认 `update-ros-apt-source.yml` 自动覆盖新目录（无需改动）**

该 workflow 用 `grep -Rl '^ARG ROS_APT_SOURCE_VERSION=' */Dockerfile` 通配所有目录，新目录应被自动纳入。验证它真的能找到：

```bash
grep -Rl '^ARG ROS_APT_SOURCE_VERSION=' */Dockerfile | sort
```
Expected: 恰好 4 行（`humble-cli jazzy-cli lyrical-cli` 的 Dockerfile + 现有 `lyrical/Dockerfile`），且不含任何 EOL 目录。若某新目录漏了该 ARG，回到 Task 2/3 补上而不是改 workflow。

- [ ] **Step 4: 提交**

```bash
git add docker-bake.hcl .github/dependabot.yml
git commit -m "chore: Register command-line images in bake and dependabot"
```

---

### Task 6: README 命令行版章节

**Files:**
- Modify: `README.md`

**Interfaces:**
- Consumes: Task 2/3 的实际 tag 与运行方式；spec §8
- Produces: 一个「命令行版（command-line）」章节 + CI 徽章表新增 3 行；对 `开展教学的方法.md` 的引用行（该行随 Task 7 的文档 commit 一起存在）

- [ ] **Step 1: 写章节**

内容按 spec §8：定位一句话、`docker run -d -p 127.0.0.1:6022:22 --memory=2g --cpus=2 -v ros2-home-s01:/home/ubuntu tiryoh/ros2-desktop-vnc:humble-cli` 示例、`ssh -p 6022 ubuntu@127.0.0.1`、与桌面版对照表（镜像大小/空闲内存/有无图形/适用场景，数字取 spec §3）、**没有**哪些东西的清单及原因、`:latest` 只属于桌面版、非默认 `USER` 时数据卷要挂到对应 `/home/<user>`、`--memory` 分档表（spec §6.4）。

- [ ] **Step 2: 徽章表加 3 行**

照现有徽章行格式，指向 `deploy-<d>-cli.yml`。

- [ ] **Step 3: 断言**

```bash
python3 - <<'EOF'
s=open("README.md").read()
for d in ["humble","jazzy","lyrical"]:
    assert f"{d}-cli" in s and f"deploy-{d}-cli.yml" in s, d
assert "latest" in s
print("ok")
EOF
```
Expected: `ok`。

- [ ] **Step 4: 提交**

```bash
git add README.md
git commit -m "docs: Document command-line images in README"
```

---

### Task 7: `开展教学的方法.md` 同步并单独入库

**Files:**
- Create: `开展教学的方法.md`（当前未跟踪文件，改后入库）

- [ ] **Step 1: 同步三处**

§3 启动模板 `ros2-cli:<distro>` → `tiryoh/ros2-desktop-vnc:<distro>-cli`；§5 改为「Gazebo 在学生本机运行，服务器容器不装 `ros-gz*`」；§7 第 1 条改为已决定（仿真在学生本机）、第 3 条改为已完成（指向 `<distro>-cli/` 与 README 章节）。并按 spec §3 把 250–400 MB/人的估算补上实测出处（空容器 68 MB、Nav2 97 MB/3% 单核、slam 34 MB）与 `--memory` 分档。

- [ ] **Step 2: README 里指向它的链接成立**

```bash
python3 -c "import os;assert os.path.exists('开展教学的方法.md');print('ok')" && grep -n "开展教学的方法" README.md
```
Expected: `ok` 且 README 至少 1 处引用。

- [ ] **Step 3: 提交（单独一笔，方便上游摘掉）**

```bash
git add 开展教学的方法.md
git commit -m "docs: Add the low-overhead ROS 2 teaching deployment note"
```

---

### Task 8: 推送、开 PR、wiki 页面

**Files:** 无（远端操作）

- [ ] **Step 1: 全分支自检**

```bash
git log --oneline origin/master..HEAD
git status --short
for f in humble-cli jazzy-cli lyrical-cli; do test -f $f/Dockerfile && test -f $f/entrypoint.sh && echo "$f ok"; done
```
Expected: 6 个 commit、工作区干净、3 行 `ok`。

- [ ] **Step 2: 推分支并向 fork 的 master 开 PR**

```bash
git push -u origin feat/ros2-cli-images
gh pr create --repo uwislab/docker-ros2-desktop-vnc-ssh-cn --base master --head feat/ros2-cli-images \
  --title "feat: Add command-line ROS 2 teaching images" --body-file /tmp/opencode/pr_body.md
```
PR 正文含：动机（内存/CPU 目标）、实测数据表（spec §3）、黑名单与两条硬依赖陷阱、本地已验证/未验证清单（哪几个 distro 跑了本地构建、哪个只靠 CI）、wiki 页尚未建的提醒、`rolling-cli` 本期撤下的实测理由。**不向 `Tiryoh/docker-ros2-desktop-vnc` 发公开 PR。**
Expected: 输出 PR URL。

- [ ] **Step 3: 建 3 个 wiki 页（必须在合并后首次 deploy 之前）**

```bash
git clone https://x-access-token:$(gh auth token)@github.com/uwislab/docker-ros2-desktop-vnc-ssh-cn.wiki.git /tmp/opencode/wiki
cd /tmp/opencode/wiki
for d in humble jazzy lyrical; do printf 'add %s-cli msg after this line\n' "$d" > "$d-cli.md"; done
```
先 `cat` 一个现有 `<d>.md`（如 `lyrical.md`）确认标记行格式与位置，再照格式生成 3 页；`git add -A && git commit -m "Add cli image wiki stub pages" && git push`。
Expected: `gh api repos/uwislab/docker-ros2-desktop-vnc-ssh-cn/wiki/humble-cli.md --jq .name` 返回文件名。

- [ ] **Step 4: 汇报**

把 PR URL、本地验证结果、CI 首轮观察点（`test-*-cli` 是否绿、Trivy 是否报 CRITICAL）交给老师；提示合并后再触发一次 `deploy-*-cli` 验证 wiki 步骤。
