# docker-bake.hcl

group "default" {
  targets = [
    "humble",
    "iron",
    "jazzy",
    "kilted",
    "lyrical",
    "rolling"
    ]
}

# Common variables
variable "REGISTRY_PREFIX" {
  default = "docker.io/tiryoh/ros2-desktop-vnc"
}

# Common settings
target "common" {
  dockerfile = "Dockerfile"
}

target "humble" {
  inherits = ["common"]
  context = "humble"
  tags = [
    "${REGISTRY_PREFIX}:humble",
  ]
  platforms = ["linux/amd64", "linux/arm64"]
}

target "iron" {
  inherits = ["common"]
  context = "iron"
  tags = [
    "${REGISTRY_PREFIX}:iron"
  ]
  platforms = ["linux/amd64", "linux/arm64"]
}

target "jazzy" {
  inherits = ["common"]
  context = "jazzy"
  tags = [
    "${REGISTRY_PREFIX}:jazzy",
    "${REGISTRY_PREFIX}:latest"
  ]
  platforms = ["linux/amd64", "linux/arm64"]
}

target "kilted" {
  inherits = ["common"]
  context = "kilted"
  tags = [
    "${REGISTRY_PREFIX}:kilted"
  ]
  platforms = ["linux/amd64", "linux/arm64"]
}

target "lyrical" {
  inherits = ["common"]
  context = "lyrical"
  tags = [
    "${REGISTRY_PREFIX}:lyrical"
  ]
  platforms = ["linux/amd64", "linux/arm64"]
}

target "rolling" {
  inherits = ["common"]
  context = "rolling"
  tags = [
    "${REGISTRY_PREFIX}:rolling"
  ]
  platforms = ["linux/amd64", "linux/arm64"]
}

# Command-line images (no desktop environment). Intentionally excluded from
# the default group so that `docker buildx bake` keeps building desktop only.
target "humble-cli" {
  inherits = ["common"]
  context = "humble-cli"
  tags = [
    "${REGISTRY_PREFIX}:humble-cli"
  ]
  platforms = ["linux/amd64", "linux/arm64"]
}

target "jazzy-cli" {
  inherits = ["common"]
  context = "jazzy-cli"
  tags = [
    "${REGISTRY_PREFIX}:jazzy-cli"
  ]
  platforms = ["linux/amd64", "linux/arm64"]
}

target "lyrical-cli" {
  inherits = ["common"]
  context = "lyrical-cli"
  tags = [
    "${REGISTRY_PREFIX}:lyrical-cli"
  ]
  platforms = ["linux/amd64", "linux/arm64"]
}
