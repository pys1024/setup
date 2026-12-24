
#!/bin/bash
# Homebrew mirror one-click installation script (macOS & Linux)
# Reference: https://docs.brew.sh/Installation
#            https://docs.brew.sh/Homebrew-on-Linux
# Mirrors: Tsinghua TUNA / USTC / Aliyun

set -e

# ========== Color definitions ==========
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No color

# ========== Utility functions ==========
info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

abort() {
    error "$1"
    exit 1
}

# Check whether a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Get the current shell profile file
get_shell_profile() {
    local shell_name
    shell_name="$(basename "$SHELL")"
    case "$shell_name" in
        zsh)
            if [[ "$OSTYPE" == "linux-gnu"* ]]; then
                echo "$HOME/.zshrc"
            elif [[ -f "$HOME/.zshrc" ]]; then
                echo "$HOME/.zshrc"
            else
                echo "$HOME/.zshrc"
            fi
            ;;
        bash)
            if [[ "$OSTYPE" == "linux-gnu"* ]]; then
                echo "$HOME/.bashrc"
            elif [[ -f "$HOME/.bash_profile" ]]; then
                echo "$HOME/.bash_profile"
            else
                echo "$HOME/.bashrc"
            fi
            ;;
        *)
            if [[ "$OSTYPE" == "linux-gnu"* ]]; then
                echo "$HOME/.bashrc"
            else
                echo "$HOME/.zshrc"
            fi
            ;;
    esac
}

# ========== System detection ==========
detect_os() {
    local os
    os="$(uname -s)"
    case "$os" in
        Darwin) echo "macos" ;;
        Linux)  echo "linux" ;;
        *)      abort "This script supports macOS and Linux only; current system: $os" ;;
    esac
}

detect_arch() {
    local arch
    arch="$(uname -m)"
    case "$arch" in
        x86_64)  echo "x86_64" ;;
        arm64|aarch64) echo "arm64" ;;
        *)       abort "Unsupported processor architecture: $arch" ;;
    esac
}

# Get the Homebrew installation prefix
get_homebrew_prefix() {
    local arch="$1"
    local os="$2"
    if [[ "$os" == "linux" ]]; then
        echo "/home/linuxbrew/.linuxbrew"
    elif [[ "$arch" == "arm64" ]]; then
        echo "/opt/homebrew"
    else
        echo "/usr/local"
    fi
}

# ========== Preflight checks ==========

# Check whether Xcode Command Line Tools are installed
check_xcode_clt() {
    xcode-select -p &>/dev/null
}

# Wait for Xcode CLT installation to complete (polling)
wait_for_xcode_clt() {
    local max_wait=600  # Wait up to 10 minutes
    local elapsed=0
    local interval=5

    echo ""
    echo -e "${BOLD}${YELLOW}╔══════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}${YELLOW}║  ⏳ Waiting for Xcode Command Line Tools...     ║${NC}"
    echo -e "${BOLD}${YELLOW}║                                                  ║${NC}"
    echo -e "${BOLD}${YELLOW}║  Click \"Install\" in the dialog that appears,     ║${NC}"
    echo -e "${BOLD}${YELLOW}║  the script will continue automatically once    ║${NC}"
    echo -e "${BOLD}${YELLOW}║  installation completes.                        ║${NC}"
    echo -e "${BOLD}${YELLOW}║                                                  ║${NC}"
    echo -e "${BOLD}${YELLOW}║  💡 If you do not see a dialog, run manually:    ║${NC}"
    echo -e "${BOLD}${YELLOW}║     xcode-select --install                       ║${NC}"
    echo -e "${BOLD}${YELLOW}╚══════════════════════════════════════════════════╝${NC}"
    echo ""

    while ! check_xcode_clt; do
        if [[ $elapsed -ge $max_wait ]]; then
            echo ""
            abort "Timed out (${max_wait}s). Please install Xcode Command Line Tools manually and rerun this script:\n  xcode-select --install"
        fi
        printf "\r${BLUE}[INFO]${NC} Waiting for installation... elapsed %d s ⏳" "$elapsed"
        sleep "$interval"
        elapsed=$((elapsed + interval))
    done

    echo ""
    success "Xcode Command Line Tools installed! ✅"
    echo ""
}

preflight_check() {
    local os="$1"
    info "Running preflight checks..."

    # Check whether running as root (not recommended)
    if [[ "$EUID" -eq 0 ]]; then
        warn "Detected running as root; Homebrew does not recommend installing as root."
        warn "If you are sure you want to continue, press Enter; otherwise press Ctrl+C to exit."
        read -r
    fi

    if [[ "$os" == "macos" ]]; then
        # Check Xcode Command Line Tools (git/curl etc. on macOS depend on it)
        if ! check_xcode_clt; then
            warn "Xcode Command Line Tools not detected; this is a prerequisite for installing Homebrew."
            info "Triggering Xcode Command Line Tools installation..."
            xcode-select --install 2>/dev/null || true
            # Wait for installation to complete instead of exiting the script
            wait_for_xcode_clt
        else
            success "Xcode Command Line Tools installed ✅"
        fi
    elif [[ "$os" == "linux" ]]; then
        # Linux: check required build tools and dependencies
        info "Checking Linux build dependencies..."
        check_linux_dependencies
    fi

    # Check git
    if ! command_exists git; then
        if [[ "$os" == "macos" ]]; then
            abort "git not detected. Please make sure Xcode Command Line Tools are installed correctly:\n  xcode-select --install"
        else
            abort "git not detected. Please install git first:\n  Ubuntu/Debian: sudo apt-get install git\n  Fedora/RHEL: sudo dnf install git\n  Arch: sudo pacman -S git"
        fi
    fi

    # Check curl
    if ! command_exists curl; then
        if [[ "$os" == "macos" ]]; then
            abort "curl not detected. Please install Xcode Command Line Tools first: xcode-select --install"
        else
            abort "curl not detected. Please install curl first:\n  Ubuntu/Debian: sudo apt-get install curl\n  Fedora/RHEL: sudo dnf install curl\n  Arch: sudo pacman -S curl"
        fi
    fi
}

# ========== Linux dependency check ==========
check_linux_dependencies() {
    local missing_deps=()

    # Check basic build tools
    if ! command_exists gcc && ! command_exists cc; then
        missing_deps+=("gcc/build-essential")
    fi

    if ! command_exists make; then
        missing_deps+=("make")
    fi

    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        warn "Detected missing build dependencies: ${missing_deps[*]}"
        echo ""
        echo -e "${BOLD}Please install build tools according to your distribution:${NC}"
        if command_exists apt-get; then
            echo -e "  ${CYAN}sudo apt-get install build-essential procps curl file git${NC}"
        elif command_exists dnf; then
            echo -e "  ${CYAN}sudo dnf group install 'Development Tools'${NC}"
            echo -e "  ${CYAN}sudo dnf install procps-ng curl file git${NC}"
        elif command_exists yum; then
            echo -e "  ${CYAN}sudo yum groupinstall 'Development Tools'${NC}"
            echo -e "  ${CYAN}sudo yum install procps-ng curl file git${NC}"
        elif command_exists pacman; then
            echo -e "  ${CYAN}sudo pacman -S base-devel procps-ng curl file git${NC}"
        elif command_exists apk; then
            echo -e "  ${CYAN}sudo apk add build-base procps curl file git${NC}"
        fi
        echo ""
        echo -n -e "Continue installation? Dependencies can be installed later. [${GREEN}Y${NC}/${RED}n${NC}]: "
        read -r continue_choice
        if [[ "$continue_choice" =~ ^[Nn]$ ]]; then
            info "Installation cancelled. Please install the dependencies and rerun this script."
            exit 0
        fi
    else
        success "Linux build dependency check passed ✅"
    fi
}

# ========== Mirror selection ==========
select_mirror() {
    echo ""
    echo -e "${BOLD}${CYAN}======================================${NC}"
    echo -e "${BOLD}${CYAN}   Homebrew Mirror One-Click Installer${NC}"
    echo -e "${BOLD}${CYAN}   Author: Mintimate${NC}"
    echo -e "${BOLD}${CYAN}   Blog: https://www.mintimate.cn${NC}"
    echo -e "${BOLD}${CYAN}   GitHub: https://github.com/Mintimate${NC}"
    echo -e "${BOLD}${CYAN}======================================${NC}"
    echo ""
    echo -e "Please select a mirror:"
    echo -e "  ${GREEN}1)${NC} USTC (${CYAN}https://mirrors.ustc.edu.cn${NC})"
    echo -e "  ${GREEN}2)${NC} Aliyun (${CYAN}https://mirrors.aliyun.com/homebrew/${NC})"
    echo -e "  ${GREEN}3)${NC} Tsinghua TUNA (${CYAN}https://mirrors.tuna.tsinghua.edu.cn${NC})"
    echo -e "  ${GREEN}4)${NC} Official (no mirror, requires a good network connection)"
    echo ""
    echo -n -e "Enter option [${GREEN}1${NC}/${GREEN}2${NC}/${GREEN}3${NC}/${GREEN}4${NC}] (default: 1): "
    read -r mirror_choice

    # Use shallow clone by default
    MIRROR_NO_SHALLOW=false

    case "$mirror_choice" in
        2)
            MIRROR_NAME="Aliyun"
            BREW_GIT_REMOTE="https://mirrors.aliyun.com/homebrew/brew.git"
            HOMEBREW_CORE_GIT_REMOTE="https://mirrors.aliyun.com/homebrew/homebrew-core.git"
            HOMEBREW_BOTTLE_DOMAIN="https://mirrors.aliyun.com/homebrew/homebrew-bottles"
            HOMEBREW_API_DOMAIN="https://mirrors.aliyun.com/homebrew/homebrew-bottles/api"
            HOMEBREW_CASK_GIT_REMOTE="https://mirrors.aliyun.com/homebrew/homebrew-cask.git"
            ;;
        3)
            MIRROR_NAME="TUNA"
            BREW_GIT_REMOTE="https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/brew.git"
            HOMEBREW_CORE_GIT_REMOTE="https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/homebrew-core.git"
            HOMEBREW_BOTTLE_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles"
            HOMEBREW_API_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles/api"
            HOMEBREW_CASK_GIT_REMOTE="https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/homebrew-cask.git"
            ;;
        4)
            MIRROR_NAME="Official"
            BREW_GIT_REMOTE="https://github.com/Homebrew/brew"
            HOMEBREW_CORE_GIT_REMOTE="https://github.com/Homebrew/homebrew-core"
            HOMEBREW_BOTTLE_DOMAIN=""
            HOMEBREW_API_DOMAIN=""
            HOMEBREW_CASK_GIT_REMOTE=""
            ;;
        5)
            # 🎉 Hidden easter egg: Tencent Cloud mirror
            # Tencent Cloud uses the dumb HTTP protocol, which does not support shallow clone, so a full clone is required
            MIRROR_NAME="Tencent Cloud"
            BREW_GIT_REMOTE="https://mirrors.cloud.tencent.com/homebrew/brew.git"
            HOMEBREW_CORE_GIT_REMOTE="https://mirrors.cloud.tencent.com/homebrew/homebrew-core.git"
            HOMEBREW_BOTTLE_DOMAIN="https://mirrors.cloud.tencent.com/homebrew-bottles"
            HOMEBREW_API_DOMAIN="https://mirrors.cloud.tencent.com/homebrew-bottles/api"
            HOMEBREW_CASK_GIT_REMOTE="https://mirrors.cloud.tencent.com/homebrew/homebrew-cask.git"
            MIRROR_NO_SHALLOW=true
            ;;

        *)
            MIRROR_NAME="USTC"
            BREW_GIT_REMOTE="https://mirrors.ustc.edu.cn/brew.git"
            HOMEBREW_CORE_GIT_REMOTE="https://mirrors.ustc.edu.cn/homebrew-core.git"
            HOMEBREW_BOTTLE_DOMAIN="https://mirrors.ustc.edu.cn/homebrew-bottles"
            HOMEBREW_API_DOMAIN="https://mirrors.ustc.edu.cn/homebrew-bottles/api"
            HOMEBREW_CASK_GIT_REMOTE="https://mirrors.ustc.edu.cn/homebrew-cask.git"
            ;;
    esac

    echo ""
    if [[ "$MIRROR_NO_SHALLOW" == true ]]; then
        echo -e "${BOLD}${CYAN}🎉 Easter egg! You found the hidden Tencent Cloud mirror!${NC}"
        warn "Tencent Cloud mirror uses the dumb HTTP protocol and does not support shallow clone; a full clone will be used (slower)."
    fi
    info "Selected mirror: ${BOLD}${MIRROR_NAME}${NC}"
}

# ========== Install Homebrew ==========
install_homebrew() {
    local arch="$1"
    local os="$2"
    local prefix
    prefix="$(get_homebrew_prefix "$arch" "$os")"

    # Determine HOMEBREW_REPOSITORY
    local homebrew_repo
    if [[ "$os" == "linux" ]]; then
        homebrew_repo="$prefix/Homebrew"
    elif [[ "$arch" == "arm64" ]]; then
        homebrew_repo="$prefix"
    else
        homebrew_repo="$prefix/Homebrew"
    fi

    # Check whether already installed
    if [[ -f "$prefix/bin/brew" ]]; then
        warn "Homebrew is already installed at $prefix"
        echo -n -e "Reconfigure mirrors? [${GREEN}Y${NC}/${RED}n${NC}]: "
        read -r reinstall_choice
        if [[ "$reinstall_choice" =~ ^[Nn]$ ]]; then
            info "Skipping installation, exiting script."
            exit 0
        fi
        info "Reconfiguring mirrors for existing Homebrew..."
        configure_mirror "$prefix" "$homebrew_repo"
        configure_shell_env "$arch" "$prefix" "$os"
        success "Mirror configuration complete!"
        show_finish_info "$prefix" "$os"
        return
    fi

    info "Starting Homebrew installation..."
    info "Install prefix: $prefix"
    echo ""

    # Create installation directory and ensure correct permissions
    if [[ "$os" == "linux" ]]; then
        if [[ ! -d "$prefix" ]]; then
            info "Creating Homebrew installation directory $prefix ..."
            sudo mkdir -p "$prefix"
        fi
        sudo chown -R "$(whoami)" "$prefix"
    elif [[ "$arch" == "arm64" ]]; then
        # Apple Silicon: the entire /opt/homebrew directory is owned by Homebrew
        if [[ ! -d "$prefix" ]]; then
            info "Creating Homebrew installation directory $prefix ..."
            sudo mkdir -p "$prefix"
        fi
        sudo chown -R "$(whoami):admin" "$prefix"
    else
        # Intel Mac: /usr/local usually exists, but subdirectories may not be writable
        # Ensure the subdirectories required by Homebrew exist and are writable by the current user
        local brew_dirs=(
            "$prefix/bin"
            "$prefix/etc"
            "$prefix/include"
            "$prefix/lib"
            "$prefix/sbin"
            "$prefix/share"
            "$prefix/var"
            "$prefix/opt"
            "$prefix/Cellar"
            "$prefix/Caskroom"
            "$prefix/Homebrew"
            "$prefix/Frameworks"
        )
        local dirs_to_fix=()
        for dir in "${brew_dirs[@]}"; do
            if [[ ! -d "$dir" ]] || [[ ! -w "$dir" ]]; then
                dirs_to_fix+=("$dir")
            fi
        done
        if [[ ${#dirs_to_fix[@]} -gt 0 ]]; then
            info "Creating/fixing Homebrew directory permissions ($prefix) ..."
            sudo mkdir -p "${dirs_to_fix[@]}"
            sudo chown "$(whoami):admin" "${dirs_to_fix[@]}"
        fi
    fi

    # For Linux, HOMEBREW_REPOSITORY is a subdirectory
    if [[ "$homebrew_repo" != "$prefix" && ! -d "$homebrew_repo" ]]; then
        info "Creating Homebrew repository directory $homebrew_repo ..."
        sudo mkdir -p "$homebrew_repo"
        sudo chown -R "$(whoami)" "$homebrew_repo"
    fi

    # Install Homebrew using git clone
    info "Cloning Homebrew repository from ${MIRROR_NAME}..."

    local max_retries=3
    local retry_count=0
    local clone_success=false

    while [[ $retry_count -lt $max_retries ]]; do
        if [[ -d "$homebrew_repo/.git" ]]; then
            info "Existing git repository detected, updating... (attempt $((retry_count+1))/$max_retries)"
            git -C "$homebrew_repo" remote set-url origin "$BREW_GIT_REMOTE"
            if git -C "$homebrew_repo" fetch --force origin && git -C "$homebrew_repo" reset --hard origin/master; then
                clone_success=true
                break
            fi
        else
            info "Cloning... (attempt $((retry_count+1))/$max_retries)"
            # Use init + fetch + reset to avoid clone failures when the target directory is not empty
            git -C "$homebrew_repo" init -q
            git -C "$homebrew_repo" config remote.origin.url "$BREW_GIT_REMOTE"
            git -C "$homebrew_repo" config remote.origin.fetch "+refs/heads/*:refs/remotes/origin/*"
            local fetch_args=(--force origin)
            if [[ "$MIRROR_NO_SHALLOW" != true ]]; then
                fetch_args=(--force --depth=1 origin)
            fi
            if git -C "$homebrew_repo" fetch "${fetch_args[@]}" && git -C "$homebrew_repo" reset --hard origin/master; then
                clone_success=true
                break
            fi
        fi

        retry_count=$((retry_count+1))
        if [[ $retry_count -lt $max_retries ]]; then
            warn "Clone failed; the mirror server may be unstable (e.g. 502 error). Retrying in 3 seconds..."
            sleep 3
        fi
    done

    if [[ "$clone_success" != true ]]; then
        abort "Homebrew installation failed!\n  All $max_retries attempts failed.\n  This is usually because the selected mirror is currently unstable.\n  Suggestion: rerun the script and choose the [USTC] mirror, or try again later."
    fi

    # For Linux/Intel Mac, create the symlink: prefix/bin/brew -> ../Homebrew/bin/brew
    if [[ "$homebrew_repo" != "$prefix" ]]; then
        mkdir -p "$prefix/bin"
        ln -sf "../Homebrew/bin/brew" "$prefix/bin/brew"
    fi

    if [[ ! -f "$prefix/bin/brew" ]]; then
        abort "Homebrew installation failed! brew executable not found."
    fi

    success "Homebrew core repository cloned!"

    # Configure mirrors
    configure_mirror "$prefix" "$homebrew_repo"

    # Configure shell environment variables
    configure_shell_env "$arch" "$prefix" "$os"

    # Load environment variables immediately
    eval "$("$prefix/bin/brew" shellenv)"

    # Export mirror environment variables to the current shell session (profile variables require sourcing; set them early here)
    if [[ "$MIRROR_NAME" != "Official" ]]; then
        export HOMEBREW_BREW_GIT_REMOTE="$BREW_GIT_REMOTE"
        export HOMEBREW_CORE_GIT_REMOTE="$HOMEBREW_CORE_GIT_REMOTE"
        export HOMEBREW_BOTTLE_DOMAIN="$HOMEBREW_BOTTLE_DOMAIN"
        export HOMEBREW_API_DOMAIN="$HOMEBREW_API_DOMAIN"
        [[ -n "$HOMEBREW_CASK_GIT_REMOTE" ]] && export HOMEBREW_CASK_GIT_REMOTE="$HOMEBREW_CASK_GIT_REMOTE"
    fi

    # Update
    info "Running brew update..."
    "$prefix/bin/brew" update --force --quiet 2>/dev/null || true

    success "Homebrew installation succeeded!"
}

# ========== Configure mirrors ==========
configure_mirror() {
    local prefix="$1"
    local homebrew_repo="${2:-$prefix}"
    local shell_profile
    shell_profile="$(get_shell_profile)"

    # Remove old Homebrew mirror configuration first
    if [[ -f "$shell_profile" ]]; then
        # Create a backup
        cp "$shell_profile" "${shell_profile}.homebrew_backup.$(date +%Y%m%d%H%M%S)"

        # Remove old Homebrew mirror-related configuration and clean up extra blank lines
        local temp_file
        temp_file="$(mktemp)"
        awk '
        /HOMEBREW_BREW_GIT_REMOTE|HOMEBREW_CORE_GIT_REMOTE|HOMEBREW_BOTTLE_DOMAIN|HOMEBREW_API_DOMAIN|HOMEBREW_CASK_GIT_REMOTE|# Homebrew mirror/ { next }
        NF == 0 { blank++ }
        NF > 0 { blank=0 }
        blank <= 1 { print }
        ' "$shell_profile" > "$temp_file" 2>/dev/null || true
        mv "$temp_file" "$shell_profile"
    fi

    # Set brew git remote
    git -C "$homebrew_repo" remote set-url origin "$BREW_GIT_REMOTE" 2>/dev/null || true

    if [[ "$MIRROR_NAME" == "Official" ]]; then
        info "Using official source; old mirror configuration cleared."
        return
    fi

    info "Configuring ${MIRROR_NAME} mirror..."

    # Write new mirror configuration
    {
        echo ""
        echo "# Homebrew mirror configuration (${MIRROR_NAME})"
        echo "export HOMEBREW_BREW_GIT_REMOTE=\"$BREW_GIT_REMOTE\""
        echo "export HOMEBREW_CORE_GIT_REMOTE=\"$HOMEBREW_CORE_GIT_REMOTE\""
        echo "export HOMEBREW_BOTTLE_DOMAIN=\"$HOMEBREW_BOTTLE_DOMAIN\""
        echo "export HOMEBREW_API_DOMAIN=\"$HOMEBREW_API_DOMAIN\""
        [[ -n "$HOMEBREW_CASK_GIT_REMOTE" ]] && echo "export HOMEBREW_CASK_GIT_REMOTE=\"$HOMEBREW_CASK_GIT_REMOTE\""
    } >> "$shell_profile"

    success "Mirror environment variables written to $shell_profile"
}

# ========== Configure Shell environment ==========
configure_shell_env() {
    local arch="$1"
    local prefix="$2"
    local os="${3:-macos}"
    local shell_profile
    shell_profile="$(get_shell_profile)"

    # Remove old Homebrew environment configuration first
    if [[ -f "$shell_profile" ]]; then
        local temp_file
        temp_file="$(mktemp)"
        awk '
        /brew shellenv|# Homebrew environment/ { next }
        NF == 0 { blank++ }
        NF > 0 { blank=0 }
        blank <= 1 { print }
        ' "$shell_profile" > "$temp_file" 2>/dev/null || true
        mv "$temp_file" "$shell_profile"
    fi

    info "Configuring Homebrew environment variables in $shell_profile ..."

    local shell_name
    shell_name="$(basename "$SHELL")"

    {
        echo ""
        echo "# Homebrew environment"
        echo "eval \"\$($prefix/bin/brew shellenv)\""
    } >> "$shell_profile"

    success "Homebrew environment variables written to $shell_profile"

    # Extra GCC suggestion on Linux
    if [[ "$os" == "linux" ]]; then
        echo ""
        info "💡 Recommend running ${CYAN}brew install gcc${NC} after installation for the best experience."
    fi
}

# ========== Completion information ==========
show_finish_info() {
    local prefix="$1"
    local os="${2:-macos}"
    local shell_profile
    shell_profile="$(get_shell_profile)"

    echo ""
    echo -e "${BOLD}${GREEN}============================================${NC}"
    echo -e "${BOLD}${GREEN}       Homebrew installation/configuration complete! 🍺${NC}"
    echo -e "${BOLD}${GREEN}============================================${NC}"
    echo ""
    echo -e "  ${BOLD}Install path:${NC}  $prefix"
    echo -e "  ${BOLD}Mirror:${NC}        $MIRROR_NAME"
    echo -e "  ${BOLD}Profile:${NC}       $shell_profile"
    echo ""
    echo -e "${YELLOW}Please run the following command to apply the configuration:${NC}"
    echo ""
    echo -e "  ${CYAN}source $shell_profile${NC}"
    echo ""
    echo -e "Then verify the installation:"
    echo ""
    echo -e "  ${CYAN}brew --version${NC}"
    echo -e "  ${CYAN}brew doctor${NC}"
    echo ""
    echo -e "${BOLD}Common commands:${NC}"
    echo -e "  ${CYAN}brew install <package>${NC}     Install a package"
    echo -e "  ${CYAN}brew search <keyword>${NC}      Search for packages"
    echo -e "  ${CYAN}brew update${NC}                Update Homebrew"
    echo -e "  ${CYAN}brew upgrade${NC}               Upgrade all installed packages"
    echo -e "  ${CYAN}brew list${NC}                  List installed packages"
    echo ""

    if [[ "$os" == "linux" ]]; then
        echo -e "${BOLD}Recommended for Linux users:${NC}"
        echo -e "  ${CYAN}brew install gcc${NC}          Install GCC (may be needed to build packages)"
        echo ""
        echo -e "${BOLD}Install build dependencies (if not already installed):${NC}"
        if command_exists apt-get; then
            echo -e "  ${CYAN}sudo apt-get install build-essential${NC}"
        elif command_exists dnf; then
            echo -e "  ${CYAN}sudo dnf group install 'Development Tools'${NC}"
        elif command_exists yum; then
            echo -e "  ${CYAN}sudo yum groupinstall 'Development Tools'${NC}"
        elif command_exists pacman; then
            echo -e "  ${CYAN}sudo pacman -S base-devel${NC}"
        elif command_exists apk; then
            echo -e "  ${CYAN}sudo apk add build-base${NC}"
        fi
        echo ""
    fi

    if [[ "$MIRROR_NAME" != "Official" ]]; then
        echo -e "${BOLD}Switch back to the official source:${NC}"
        echo -e "  Edit ${CYAN}$shell_profile${NC}, remove the Homebrew mirror configuration lines, then run:"
        echo -e "  ${CYAN}git -C \"\$(brew --repo)\" remote set-url origin https://github.com/Homebrew/brew${NC}"
        echo -e "  ${CYAN}brew update-reset${NC}"
        echo ""
    fi
}

# ========== Uninstall ==========
uninstall_homebrew() {
    local arch="$1"
    local os="$2"
    local prefix
    prefix="$(get_homebrew_prefix "$arch" "$os")"

    echo ""
    echo -e "${BOLD}${RED}============================================${NC}"
    echo -e "${BOLD}${RED}       Homebrew Uninstaller 🗑️${NC}"
    echo -e "${BOLD}${RED}============================================${NC}"
    echo ""

    # Check whether Homebrew is installed
    if [[ ! -f "$prefix/bin/brew" ]]; then
        warn "Homebrew installation not detected ($prefix/bin/brew not found)."
        echo ""
        echo -e "If Homebrew is installed elsewhere, you can remove the related directories manually."
        echo -e "Common installation locations:"
        echo -e "  ${CYAN}/opt/homebrew${NC}                  (macOS Apple Silicon)"
        echo -e "  ${CYAN}/usr/local${NC}                     (macOS Intel)"
        echo -e "  ${CYAN}/home/linuxbrew/.linuxbrew${NC}     (Linux)"
        echo ""
        exit 1
    fi

    info "Detected Homebrew installed at: ${BOLD}$prefix${NC}"
    echo ""

    # Count installed packages
    local formula_count=0
    local cask_count=0
    formula_count=$("$prefix/bin/brew" list --formula 2>/dev/null | wc -l | tr -d ' ') || true
    cask_count=$("$prefix/bin/brew" list --cask 2>/dev/null | wc -l | tr -d ' ') || true

    if [[ "$formula_count" -gt 0 || "$cask_count" -gt 0 ]]; then
        warn "Currently installed: ${BOLD}${formula_count}${NC}${YELLOW} Formula(s), ${BOLD}${cask_count}${NC}${YELLOW} Cask(s).${NC}"
    fi

    echo ""
    echo -e "${BOLD}${YELLOW}⚠️  This operation will perform the following steps:${NC}"
    echo -e "  1. Uninstall all installed Cask applications"
    echo -e "  2. Uninstall all installed Formula packages"
    echo -e "  3. Remove the Homebrew installation directory ($prefix)"
    echo -e "  4. Clean related cache directories"
    echo -e "  5. Remove Homebrew environment variables from the shell profile"
    echo ""
    echo -e "${BOLD}${RED}This operation is irreversible!${NC}"
    echo ""
    echo -n -e "Confirm uninstalling Homebrew? Type ${RED}yes${NC} to confirm: "
    read -r confirm

    if [[ "$confirm" != "yes" ]]; then
        info "Uninstall cancelled."
        exit 0
    fi

    echo ""

    # Step 1: Uninstall all Casks
    if [[ "$cask_count" -gt 0 ]]; then
        info "Uninstalling all Cask applications..."
        local cask_list
        cask_list=$("$prefix/bin/brew" list --cask 2>/dev/null) || true
        if [[ -n "$cask_list" ]]; then
            echo "$cask_list" | while read -r cask; do
                echo -e "  ${CYAN}Uninstalling Cask:${NC} $cask"
                "$prefix/bin/brew" uninstall --cask --force "$cask" 2>/dev/null || true
            done
        fi
        success "Cask applications uninstalled."
    fi

    # Step 2: Uninstall all Formulae
    if [[ "$formula_count" -gt 0 ]]; then
        info "Uninstalling all Formula packages..."
        local formula_list
        formula_list=$("$prefix/bin/brew" list --formula 2>/dev/null) || true
        if [[ -n "$formula_list" ]]; then
            echo "$formula_list" | while read -r formula; do
                echo -e "  ${CYAN}Uninstalling Formula:${NC} $formula"
                "$prefix/bin/brew" uninstall --formula --force "$formula" 2>/dev/null || true
            done
        fi
        success "Formula packages uninstalled."
    fi

    # Step 3: Run brew cleanup
    info "Cleaning Homebrew caches..."
    "$prefix/bin/brew" cleanup --prune=all -s 2>/dev/null || true

    # Step 4: Remove Homebrew-related directories
    info "Removing Homebrew installation directories..."

    # Directory list defined with reference to the official uninstall script
    local homebrew_dirs=()

    if [[ "$os" == "linux" ]]; then
        # Linux: the entire /home/linuxbrew/.linuxbrew belongs to Homebrew
        homebrew_dirs=(
            "$prefix"
        )
    elif [[ "$arch" == "arm64" ]]; then
        # Apple Silicon: the entire /opt/homebrew belongs to Homebrew
        homebrew_dirs=(
            "$prefix"
        )
    else
        # Intel Mac: only remove Homebrew-related subdirectories under /usr/local
        homebrew_dirs=(
            "$prefix/Homebrew"
            "$prefix/Caskroom"
            "$prefix/Cellar"
            "$prefix/bin/brew"
            "$prefix/share/doc/homebrew"
            "$prefix/etc/bash_completion.d/brew"
            "$prefix/lib/homebrew"
            "$prefix/share/man/man1/brew.1"
            "$prefix/share/zsh/site-functions/_brew"
            "$prefix/var/homebrew"
            "$prefix/opt"
        )
    fi

    # Generic cache directories
    local cache_dirs=()
    if [[ "$os" == "linux" ]]; then
        cache_dirs=(
            "$HOME/.cache/Homebrew"
            "$HOME/.local/share/Homebrew"
        )
    else
        cache_dirs=(
            "$HOME/Library/Caches/Homebrew"
            "$HOME/Library/Logs/Homebrew"
        )
    fi

    for dir in "${homebrew_dirs[@]}"; do
        if [[ -e "$dir" ]]; then
            echo -e "  ${RED}Removing:${NC} $dir"
            sudo rm -rf "$dir"
        fi
    done

    for dir in "${cache_dirs[@]}"; do
        if [[ -e "$dir" ]]; then
            echo -e "  ${RED}Removing cache:${NC} $dir"
            rm -rf "$dir"
        fi
    done

    success "Homebrew directory cleanup complete."

    # Step 5: Clean Homebrew-related configuration from the shell profile
    info "Cleaning shell profile..."
    local shell_profile
    shell_profile="$(get_shell_profile)"

    if [[ -f "$shell_profile" ]]; then
        # Create a backup
        cp "$shell_profile" "${shell_profile}.homebrew_uninstall_backup.$(date +%Y%m%d%H%M%S)"

        local temp_file
        temp_file="$(mktemp)"
        awk '
        /HOMEBREW_BREW_GIT_REMOTE|HOMEBREW_CORE_GIT_REMOTE|HOMEBREW_BOTTLE_DOMAIN|HOMEBREW_API_DOMAIN|HOMEBREW_CASK_GIT_REMOTE/ { next }
        /brew shellenv/ { next }
        /# Homebrew mirror/ { next }
        /# Homebrew environment/ { next }
        NF == 0 { blank++ }
        NF > 0 { blank=0 }
        blank <= 1 { print }
        ' "$shell_profile" > "$temp_file" 2>/dev/null || true
        mv "$temp_file" "$shell_profile"

        success "Cleaned Homebrew-related configuration from $shell_profile."
    fi

    echo ""
    echo -e "${BOLD}${GREEN}============================================${NC}"
    echo -e "${BOLD}${GREEN}       Homebrew uninstall complete! ✅${NC}"
    echo -e "${BOLD}${GREEN}============================================${NC}"
    echo ""
    echo -e "  ${BOLD}Cleaned profile:${NC} $shell_profile"
    echo -e "  ${BOLD}Backup file:${NC} ${shell_profile}.homebrew_uninstall_backup.*"
    echo ""
    echo -e "${YELLOW}Please run the following command to apply the configuration:${NC}"
    echo ""
    echo -e "  ${CYAN}source $shell_profile${NC}"
    echo ""
    echo -e "Or simply reopen your terminal."
    echo ""
}

# ========== Main flow ==========
main() {
    # Detect system
    local os arch
    os="$(detect_os)"
    arch="$(detect_arch)"

    if [[ "$os" == "macos" ]]; then
        info "Detected system: ${BOLD}macOS${NC} (${arch})"
    else
        info "Detected system: ${BOLD}Linux${NC} (${arch})"
    fi

    # Handle command-line arguments
    if [[ "${1:-}" == "--uninstall" || "${1:-}" == "-u" ]]; then
        uninstall_homebrew "$arch" "$os"
        exit 0
    fi

    # Select mirror
    select_mirror

    # Preflight checks
    preflight_check "$os"

    # Install Homebrew
    install_homebrew "$arch" "$os"

    # Show completion information
    local prefix
    prefix="$(get_homebrew_prefix "$arch" "$os")"
    show_finish_info "$prefix" "$os"
}

# Run main flow
main "$@"
