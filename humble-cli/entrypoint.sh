#!/bin/bash
# Entrypoint for the command-line images: create the account, prepare $HOME (which is
# usually a data volume masking the image's content) and run sshd in the foreground.

set -eu

USER=${USER:-ubuntu}
PASSWORD=${PASSWORD:-ubuntu}

if [ "$USER" = "root" ]; then
    echo "ERROR: USER=root is not supported in the command-line images." >&2
    echo "       Root login is disabled (PermitRootLogin no) by design." >&2
    echo "       Set USER to an unprivileged account name, e.g. -e USER=ubuntu." >&2
    exit 1
fi

# Create the account only when it does not exist yet: the data volume keeps $HOME across
# container recreations, while /etc/passwd does not.
if ! id -u "$USER" >/dev/null 2>&1; then
    echo "* creating user: $USER"
    useradd --create-home --shell /bin/bash --user-group --groups adm,sudo "$USER"
fi

printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$USER" > "/etc/sudoers.d/90-$USER"
chmod 0440 "/etc/sudoers.d/90-$USER"

if ! echo "$USER:$PASSWORD" | /usr/sbin/chpasswd 2> /dev/null; then
    echo "  failed to set the password for $USER"
fi
if [ "$PASSWORD" = "ubuntu" ]; then
    echo "WARNING: the default password is in use. Set PASSWORD to a per-student password."
fi

# Use the home directory recorded in passwd: $HOME points at /root at container start,
# while the data volume is mounted at the student's home.
HOME_DIR=$(getent passwd "$USER" | cut -d: -f6)

# A freshly mounted volume is empty, so everything the image put in $HOME has to be
# rewritten at every start instead of only at build time.
BASHRC_PATH="$HOME_DIR/.bashrc"
touch "$BASHRC_PATH"
grep -F "source /opt/ros/$ROS_DISTRO/setup.bash" "$BASHRC_PATH" > /dev/null 2>&1 || cat >> "$BASHRC_PATH" << EOF
source /opt/ros/$ROS_DISTRO/setup.bash
if [ -d /usr/lib/ccache ]; then export PATH="/usr/lib/ccache:\$PATH"; fi
export CCACHE_DIR="\$HOME/.ccache"
# export ROS_DISCOVERY_SERVER=<server address>:11811
EOF

# sshd refuses to start without host keys; generate them once per container instead of
# baking a shared key pair into the image.
if ! ls /etc/ssh/ssh_host_*_key > /dev/null 2>&1; then
    echo "* generating SSH host keys"
    ssh-keygen -A
fi
mkdir -p /run/sshd && chmod 0755 /run/sshd

# rosdep metadata resolved at build time lives under /root; copy it into the volume so
# that `rosdep install` works before the student has network access.
mkdir -p "$HOME_DIR/.ros" "$HOME_DIR/.ccache"
if [ ! -d "$HOME_DIR/.ros/rosdep" ] && [ -d /root/.ros/rosdep ]; then
    cp -r /root/.ros/rosdep "$HOME_DIR/.ros/rosdep"
fi
chown -R "$USER:$USER" "$HOME_DIR"
[ -d /dev/snd ] && chgrp -R adm /dev/snd 2> /dev/null || true

echo "============================================================================================"
echo "Launched the command-line container (ROS 2 $ROS_DISTRO)."
echo "Log in with:  ssh -p <host port> $USER@<server address>"
echo ""
echo "NOTE 1: RViz and Gazebo are not part of this image. Install the same ROS 2 distro on the"
echo "        student laptop and join this container's DDS domain to visualize topics."
echo "NOTE 2: Resource limits are set by the container runtime, e.g. --memory=2g --cpus=2."
echo "NOTE 3: Root login is disabled. The account has sudo inside its own container."
echo "============================================================================================"

# clearup
PASSWORD=

exec /usr/sbin/sshd -D -e
