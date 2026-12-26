#!/usr/bin/env bash
# Cross-platform package installation script

set -euo pipefail
# Font helpers (kept here; could be split into fonts.sh and sourced)
has_nerd_font() {
    # Detect any Nerd Font; capture output first to avoid a pipefail/SIGPIPE race
    local fonts
    fonts=$(fc-list 2>/dev/null || true)
    grep -qi "Nerd Font" <<<"$fonts"
}

install_nerd_font_macos() {
    local casks
    casks=$(brew list --cask 2>/dev/null || true)
    if grep -q '^font-agave-nerd-font$' <<<"$casks"; then
        success "Nerd Font (Agave) is already installed."
        return 0
    fi
    info "Installing Agave Nerd Font via Homebrew..."
    brew install --cask font-agave-nerd-font
}

install_nerd_font_linux() {
    if has_nerd_font; then
        success "Nerd Font appears installed."
        return 0
    fi
    info "Installing Agave Nerd Font..."
    local version="3.5.1"
    local url="https://github.com/ryanoasis/nerd-fonts/releases/download/v${version}/Agave.zip"
    local staging font_dir
    staging=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-fonts.XXXXXX")
    font_dir="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/AgaveNerdFont"
    if wget -q -O "$staging/Agave.zip" "$url" && unzip -oq "$staging/Agave.zip" '*.ttf' -d "$staging/fonts"; then
        local fonts=("$staging/fonts/"*.ttf)
        if [[ -f "${fonts[0]}" ]]; then
            mkdir -p "$font_dir"
            cp "${fonts[@]}" "$font_dir/"
            fc-cache -f "$font_dir" >/dev/null 2>&1 || true
        else
            warning "Agave archive contained no TrueType fonts"
        fi
    else
        warning "Agave Nerd Font download failed"
    fi
    rm -rf -- "$staging"
}

install_nerd_font_windows() {
    warning "Please manually install a Nerd Font (e.g., Agave Nerd Font) from https://www.nerdfonts.com/font-downloads and set it in your terminal preferences."
}

# Print the path of an existing Homebrew-on-Linux brew executable
linuxbrew_bin() {
    local prefix
    for prefix in /home/linuxbrew/.linuxbrew "$HOME/.linuxbrew"; do
        if [[ -x "$prefix/bin/brew" ]]; then
            printf '%s\n' "$prefix/bin/brew"
            return 0
        fi
    done
    return 1
}

# Colors for output
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m' # No Color

# Logging functions
info() { echo -e "${BLUE}ℹ️  $*${NC}"; }
success() { echo -e "${GREEN}✅ $*${NC}"; }
warning() { echo -e "${YELLOW}⚠️  $*${NC}"; }
error() { echo -e "${RED}❌ $*${NC}"; }

# OS Detection
detect_os() {
    case "$(uname -s)" in
        Darwin*) echo "macos" ;;
        Linux*) echo "linux" ;;
        CYGWIN*|MINGW*|MSYS*) echo "windows" ;;
        *) echo "unknown" ;;
    esac
}

detect_arch() {
    local arch
    arch=$(uname -m)
    case "$arch" in
        x86_64) echo "amd64" ;;
        arm64|aarch64) echo "arm64" ;;
        armv7l) echo "arm" ;;
        *) echo "$arch" ;;
    esac
}

detect_linux_distro() {
    if [[ -f /etc/os-release ]]; then
        awk -F= '/^ID=/{gsub(/"/,"",$2); print $2}' /etc/os-release
    else
        echo "unknown"
    fi
}

# Check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Install a package if it doesn't exist
install_if_missing() {
    local package="$1"
    local install_cmd="$2"
    local check_cmd="${3:-$package}"
    
    if command_exists "$check_cmd"; then
        info "$package is already installed"
        return 0
    fi
    
    info "Installing $package..."
    
    # Temporarily disable exit on error for the install command
    set +e
    local output
    output=$(eval "$install_cmd" 2>&1)
    local install_result=$?
    set -e
    
    # Check if the package is now available, regardless of install command exit code
    if command_exists "$check_cmd"; then
        success "$package is available"
        return 0
    else
        # If brew reports already installed, treat as success (broaden match)
        if [[ "$output" == *"already installed"* ]] || [[ "$output" == *"is already installed"* ]] || [[ "$output" == *"up-to-date"* ]] || [[ "$output" == *"Warning: "* && "$output" == *"is already installed"* ]]; then
            warning "$package was already installed (brew output)"
            return 0
        fi
        # If Homebrew output indicates a successful install (for plugins, fonts, etc.)
        if [[ "$output" == *"Pouring"* ]] || [[ "$output" == *"Caveats"* ]] || [[ "$output" == *"Summary"* ]]; then
            success "$package was installed (brew output)"
            return 0
        fi
        if [[ $install_result -eq 0 ]]; then
            error "Failed to install $package (exit code: 0). Output: $output"
        else
            error "Failed to install $package (exit code: $install_result). Output: $output"
        fi
        return 1
    fi
}

# Install a Homebrew cask unless it is already installed
install_cask_if_missing() {
    local cask="$1" casks output
    casks=$(brew list --cask 2>/dev/null || true)
    if grep -qx "$cask" <<<"$casks"; then
        info "$cask cask is already installed"
        return 0
    fi

    info "Installing $cask cask..."
    if output=$(brew install --cask "$cask" 2>&1); then
        success "$cask cask installed"
    else
        error "Failed to install $cask cask. Output: $output"
        return 1
    fi
}

# Package installation functions
install_packages_macos() {
    info "Installing macOS packages..."
    
    # Install Homebrew if not present
    if ! command_exists brew; then
        info "Installing Homebrew..."
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        
        # Add Homebrew to PATH for this session
        if [[ "$(uname -m)" == "arm64" ]]; then
            export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
        else
            export PATH="/usr/local/bin:/usr/local/sbin:$PATH"
        fi
    fi
    
    # Update Homebrew
    brew update
    
    # Core utilities
    local core_packages=(
        "coreutils"
        "findutils" 
        "gnu-tar"
        "gnu-which"
        "gnu-sed"
        "gawk"
        "grep"
    )
    
    # Development tools
    local dev_packages=(
        "git"
        "git-lfs"
        "gh"
        "vim"
        "neovim"
        "curl"
        "wget"
        "httpie"
        "shellcheck"
    )
    
    # Shell enhancements
    local shell_packages=(
        "zsh"
        "zsh-completions"
        "zsh-syntax-highlighting"
        "zsh-autosuggestions"
    )
    
    # Modern CLI tools
    local modern_packages=(
        "bat"
        "eza"
        "fd"
        "fzf"
        "ripgrep"
        "tree"
        "jq"
        "htop"
        "ncdu"
        "tldr"
        "thefuck"
    )
    
    # Development languages and tools
    local lang_packages=(
        "node"
        "python@3.15"
        "go"
        "rust"
        "ruby"
    )
    
    # Optional packages
    local optional_packages=(
        "docker"
        "docker-compose"
        "tmux"
        "screen"
        "ansible"
        "terraform"
    )
    
    # Install package groups
    for package in "${core_packages[@]}"; do
        install_if_missing "$package" "brew install $package"
    done
    
    for package in "${dev_packages[@]}"; do
        install_if_missing "$package" "brew install $package"
    done
    
    for package in "${shell_packages[@]}"; do
        install_if_missing "$package" "brew install $package"
    done
    
    for package in "${modern_packages[@]}"; do
        install_if_missing "$package" "brew install $package"
    done
    
    for package in "${lang_packages[@]}"; do
        install_if_missing "$package" "brew install $package"
    done

    # Java follows the newest LTS line (next: 29, Sept 2027); update when it ships
    install_cask_if_missing temurin@25

    # Install Nerd Font
    install_nerd_font_macos
    
    # Optional packages: install if DOTFILES_INSTALL_OPTIONALS=true
    if [[ "${DOTFILES_INSTALL_OPTIONALS:-false}" == "true" ]]; then
        for package in "${optional_packages[@]}"; do
            install_if_missing "$package" "brew install $package"
        done
    fi
    
    success "macOS package installation completed!"
}

install_packages_ubuntu() {
    info "Installing Ubuntu/Debian packages..."
    
    # Update package list
    sudo apt update
    
    # Core packages
    local core_packages=(
        "git"
        "curl"
        "wget"
        "vim"
        "neovim"
        "zsh"
        "build-essential"
        "software-properties-common"
        "apt-transport-https"
        "ca-certificates"
        "gnupg"
        "lsb-release"
        "procps"
        "file"
    )
    
    # Development tools
    local dev_packages=(
        "python3"
        "python3-pip"
        "python3-venv"
        "nodejs"
        "npm"
        "ruby"
        "ruby-dev"
        "default-jdk"
        "golang-go"
        "shellcheck"
    )
    
    # CLI tools available in apt
    local cli_packages=(
        "tree"
        "htop"
        "ncdu"
        "jq"
        "unzip"
        "zip"
        "p7zip-full"
        "tmux"
        "screen"
        "silversearcher-ag"
    )
    
    # Install core packages
    info "Installing core packages..."
    sudo apt install -y "${core_packages[@]}"
    
    # Install development packages
    info "Installing development packages..."
    sudo apt install -y "${dev_packages[@]}"
    
    # Install CLI tools
    info "Installing CLI tools..."
    sudo apt install -y "${cli_packages[@]}"
    
    # Install modern CLI tools (may require manual installation)
    install_modern_tools_ubuntu
    
    # Install zsh plugins
    install_zsh_plugins_ubuntu

    # Install Nerd Font
    install_nerd_font_linux
    
    success "Ubuntu package installation completed!"
}

install_modern_tools_ubuntu() {
    info "Installing modern CLI tools..."
    
    # Create local bin directory
    mkdir -p "$HOME/.local/bin"
    
    # Install bat (better cat)
    if ! command_exists bat && ! command_exists batcat; then
        sudo apt install -y bat
    fi
    
    # Install fd (better find)
    if ! command_exists fd && ! command_exists fdfind; then
        sudo apt install -y fd-find
    fi
    if command_exists fdfind && ! command_exists fd; then
        ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
    fi
    
    # Install ripgrep (better grep)
    if ! command_exists rg; then
        sudo apt install -y ripgrep
    fi
    
    # Install eza from configured apt repositories when available.
    if ! command_exists eza; then
        if apt-cache show eza >/dev/null 2>&1; then
            sudo apt install -y eza
        else
            warning "eza is not available from the configured apt repositories"
        fi
    fi
    
    # Install fzf (fuzzy finder)
    if ! command_exists fzf; then
        if [[ -d "$HOME/.fzf" ]]; then
            warning "fzf directory already exists, updating..."
            cd "$HOME/.fzf" && git pull
        else
            git clone --depth 1 https://github.com/junegunn/fzf.git "$HOME/.fzf"
        fi
        "$HOME/.fzf/install" --all --no-bash --no-fish
    fi
    
    # Install GitHub CLI
    if ! command_exists gh; then
        curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
        sudo apt update
        sudo apt install gh -y
    fi
    
    success "Modern CLI tools installed!"
}

install_zsh_plugins_ubuntu() {
    info "Installing ZSH plugins..."
    
    # Install zsh-syntax-highlighting
    if [[ ! -d "$HOME/.local/share/zsh/plugins/zsh-syntax-highlighting" ]]; then
        mkdir -p "$HOME/.local/share/zsh/plugins"
        git clone https://github.com/zsh-users/zsh-syntax-highlighting.git \
            "$HOME/.local/share/zsh/plugins/zsh-syntax-highlighting"
    fi
    
    # Install zsh-autosuggestions
    if [[ ! -d "$HOME/.local/share/zsh/plugins/zsh-autosuggestions" ]]; then
        mkdir -p "$HOME/.local/share/zsh/plugins"
        git clone https://github.com/zsh-users/zsh-autosuggestions.git \
            "$HOME/.local/share/zsh/plugins/zsh-autosuggestions"
    fi
    
    # Install fzf-tab
    if [[ ! -d "$HOME/.local/share/zsh/plugins/fzf-tab" ]]; then
        mkdir -p "$HOME/.local/share/zsh/plugins"
        git clone https://github.com/Aloxaf/fzf-tab.git \
            "$HOME/.local/share/zsh/plugins/fzf-tab"
    fi
    
    success "ZSH plugins installed!"
}

install_packages_fedora() {
    info "Installing Fedora packages..."
    
    # Update package list
    sudo dnf update -y
    
    # Core packages
    local packages=(
        "git"
        "curl"
        "wget"
        "vim"
        "neovim"
        "zsh"
        "gcc"
        "gcc-c++"
        "make"
        "procps-ng"
        "file"
        "python3"
        "python3-pip"
        "nodejs"
        "npm"
        "ruby"
        "ruby-devel"
        "java-25-openjdk-devel"
        "golang"
        "tree"
        "htop"
        "ncdu"
        "jq"
        "unzip"
        "p7zip"
        "tmux"
        "screen"
        "the_silver_searcher"
        "bat"
        "fd-find"
        "ripgrep"
        "fzf"
    )
    
    sudo dnf install -y "${packages[@]}"
    
    success "Fedora package installation completed!"
}

install_packages_arch() {
    info "Installing Arch Linux packages..."
    
    # Core packages
    local packages=(
        "git"
        "curl"
        "wget"
        "vim"
        "neovim"
        "zsh"
        "base-devel"
        "procps-ng"
        "file"
        "python"
        "python-pip"
        "nodejs"
        "npm"
        "ruby"
        "jdk25-openjdk"
        "go"
        "tree"
        "htop"
        "ncdu"
        "jq"
        "unzip"
        "p7zip"
        "tmux"
        "screen"
        "the_silver_searcher"
        "bat"
        "fd"
        "ripgrep"
        "fzf"
        "eza"
    )
    
    sudo pacman -Syu --needed "${packages[@]}"
    
    success "Arch Linux package installation completed!"
}

# Homebrew complements the distro package manager on Linux. An existing
# installation is always activated; a new one is installed only when
# DOTFILES_INSTALL_HOMEBREW=true.
setup_homebrew_linux() {
    local brew_bin installer

    if command_exists brew; then
        success "Homebrew is available: $(command -v brew)"
        return 0
    fi

    if ! brew_bin=$(linuxbrew_bin); then
        if [[ "${DOTFILES_INSTALL_HOMEBREW:-false}" != "true" ]]; then
            info "Homebrew for Linux not installed (set DOTFILES_INSTALL_HOMEBREW=true to install it)"
            return 0
        fi
        case "$(detect_arch)" in
            amd64|arm64) ;;
            *)
                warning "Homebrew does not support architecture $(detect_arch); skipping"
                return 0
                ;;
        esac

        info "Installing Homebrew for Linux..."
        installer=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh) || {
            error "Failed to download the Homebrew installer"
            return 1
        }
        NONINTERACTIVE=1 /bin/bash -c "$installer"
        brew_bin=$(linuxbrew_bin) || {
            error "Homebrew installation did not provide a brew executable"
            return 1
        }
    fi

    # Make brew available to the rest of this script and its child processes
    eval "$("$brew_bin" shellenv)"
    success "Homebrew is available: $brew_bin"
}

# Version manager installation
install_version_managers() {
    info "Installing version managers..."
    
    # Install NVM (Node Version Manager)
    if [[ ! -d "$HOME/.nvm" ]]; then
        info "Installing NVM..."
        curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.42.0/install.sh | bash
    fi
    
    # Install pyenv (Python Version Manager)
    if ! command_exists pyenv; then
        if [[ "$(detect_os)" == "macos" ]]; then
            info "Installing pyenv..."
            brew install pyenv
        elif [[ -d "$HOME/.pyenv/.git" ]]; then
            warning "pyenv directory already exists, updating..."
            git -C "$HOME/.pyenv" pull
            # Add pyenv to PATH for current session if not already there
            if [[ ":$PATH:" != *":$HOME/.pyenv/bin:"* ]]; then
                export PATH="$HOME/.pyenv/bin:$PATH"
            fi
        elif [[ -d "$HOME/.pyenv" ]]; then
            warning "$HOME/.pyenv exists but is not a git checkout; skipping pyenv install"
        else
            info "Installing pyenv..."
            curl https://pyenv.run | bash
        fi
    fi
    
    # Install rbenv (Ruby Version Manager)
    if ! command_exists rbenv; then
        info "Installing rbenv..."
        if [[ "$(detect_os)" == "macos" ]]; then
            brew install rbenv
        else
            if [[ -d "$HOME/.rbenv" ]]; then
                warning "rbenv directory already exists, updating..."
                cd "$HOME/.rbenv" && git pull
                if [[ -d "$HOME/.rbenv/plugins/ruby-build" ]]; then
                    cd "$HOME/.rbenv/plugins/ruby-build" && git pull
                else
                    git clone https://github.com/rbenv/ruby-build.git "$HOME/.rbenv/plugins/ruby-build"
                fi
            else
                git clone https://github.com/rbenv/rbenv.git "$HOME/.rbenv"
                git clone https://github.com/rbenv/ruby-build.git "$HOME/.rbenv/plugins/ruby-build"
            fi
        fi
    fi
    
    # Install rustup (Rust toolchain)
    if ! command_exists rustup; then
        info "Installing rustup..."
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
    fi
    
    success "Version managers installed!"
}

# Development tools
install_dev_tools() {
    info "Installing additional development tools..."
    
    # Optional: Docker install if DOTFILES_INSTALL_DOCKER=true
    if [[ "${DOTFILES_INSTALL_DOCKER:-false}" == "true" ]]; then
        if [[ "$(detect_os)" == "macos" ]]; then
            warning "Install Docker Desktop manually: https://www.docker.com/products/docker-desktop"
        elif [[ "$(detect_linux_distro)" == "ubuntu" ]]; then
            curl -fsSL https://get.docker.com -o get-docker.sh
            sudo sh get-docker.sh
            sudo usermod -aG docker "$USER" || true
            rm -f get-docker.sh
        fi
    fi
    
    # Install Vim-Plug
    if [[ ! -f "$HOME/.vim/autoload/plug.vim" ]]; then
        info "Installing Vim-Plug..."
        curl -fLo "$HOME/.vim/autoload/plug.vim" --create-dirs \
            https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
    fi
    
    success "Development tools installed!"
}

# Main installation function
main() {
    local os
    local distro
    
    os=$(detect_os)
    
    info "Detected OS: $os"
    info "Architecture: $(detect_arch)"
    
    case "$os" in
        macos)
            install_packages_macos
            ;;
        linux)
            distro=$(detect_linux_distro)
            info "Detected Linux distribution: $distro"
            case "$distro" in
                ubuntu|debian)
                    install_packages_ubuntu
                    ;;
                fedora|centos|rhel)
                    install_packages_fedora
                    ;;
                arch|manjaro)
                    install_packages_arch
                    ;;
                *)
                    warning "Unsupported Linux distro '$distro'. Defaulting to Ubuntu/Debian flow."
                    install_packages_ubuntu
                    ;;
            esac
            setup_homebrew_linux
            ;;
        windows)
            install_nerd_font_windows
            warning "Windows/WSL detected. Please install packages manually."
            ;;
        *)
            error "Unsupported operating system: $os"
            exit 1
            ;;
    esac
    
    # Install version managers
    install_version_managers
    
    # Install additional development tools
    install_dev_tools
    
    success "Package installation completed!"
    warning "Please restart your terminal or source your shell configuration to use the new tools."
}

# Show help
show_help() {
    cat << EOF
Cross-Platform Package Installation Script

This script installs essential development tools and utilities for macOS and Linux.

USAGE:
    $0 [OPTIONS]

OPTIONS:
    -h, --help      Show this help message
    --dry-run       Show what would be installed (not implemented yet)

SUPPORTED SYSTEMS:
    - macOS (Intel & Apple Silicon)
    - Ubuntu/Debian
    - Fedora/CentOS/RHEL
    - Arch Linux/Manjaro

INSTALLED PACKAGES:
    Core Tools:     git, curl, wget, vim, neovim, zsh
    Modern CLI:     bat, eza, fd, fzf, ripgrep, tree, jq
    Languages:      Python, Node.js, Go, Rust, Ruby, Java
    Version Mgrs:   nvm, pyenv, rbenv, rustup
    Optional:       Docker, tmux, screen

ENVIRONMENT:
    DOTFILES_INSTALL_OPTIONALS=true  Install optional packages (macOS)
    DOTFILES_INSTALL_DOCKER=true     Install Docker (Ubuntu)
    DOTFILES_INSTALL_HOMEBREW=true   Install Homebrew on Linux, next to the
                                     distro package manager (apt, dnf, pacman).
                                     An existing Homebrew is always activated.

EOF
}

# Parse arguments
case "${1:-}" in
    -h|--help)
        show_help
        exit 0
        ;;
    --dry-run)
        warning "Dry run mode not implemented yet"
        exit 1
        ;;
    "")
        main
        ;;
    *)
        error "Unknown option: $1"
        show_help
        exit 1
        ;;
esac
