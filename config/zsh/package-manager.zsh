# Cross-platform package manager wrapper functions
#
# pkg_manager picks the manager used by the pkg_* helpers:
#   - DOTFILES_PKG_MANAGER=brew|apt|dnf|yum|pacman forces a manager.
#   - Otherwise macOS uses Homebrew, and Linux prefers the distro manager and
#     falls back to Homebrew (Linuxbrew) when none is installed.
# Homebrew therefore works next to apt on Linux, e.g.
#   DOTFILES_PKG_MANAGER=brew pkg_install eza

_pkg_msg() { print -ru2 -- "$*"; }

pkg_manager() {
    local requested="${DOTFILES_PKG_MANAGER:-}" manager

    case "$requested" in
        "") ;;
        brew|apt|dnf|yum|pacman)
            if "has_$requested"; then
                print -r -- "$requested"
                return 0
            fi
            _pkg_msg "DOTFILES_PKG_MANAGER=$requested is not installed"
            return 1
            ;;
        *)
            _pkg_msg "Unsupported DOTFILES_PKG_MANAGER: $requested (use brew, apt, dnf, yum or pacman)"
            return 1
            ;;
    esac

    if is_macos; then
        if has_brew; then
            print -r -- brew
            return 0
        fi
    elif is_linux; then
        for manager in apt dnf yum pacman brew; do
            if "has_$manager"; then
                print -r -- "$manager"
                return 0
            fi
        done
    fi

    _pkg_msg "No supported package manager found"
    return 1
}

# Universal package install function
pkg_install() {
    if [[ $# -eq 0 ]]; then
        echo "Usage: pkg_install <package1> [package2] ..."
        return 1
    fi

    local manager
    manager=$(pkg_manager) || return 1

    _pkg_msg "Installing packages with $manager: $*"

    case "$manager" in
        brew) brew install "$@" ;;
        apt) sudo apt update && sudo apt install -y "$@" ;;
        dnf) sudo dnf install -y "$@" ;;
        yum) sudo yum install -y "$@" ;;
        pacman) sudo pacman -S --needed "$@" ;;
    esac
}

# Universal package search function
pkg_search() {
    local query="$1"

    if [[ -z "$query" ]]; then
        echo "Usage: pkg_search <package_name>"
        return 1
    fi

    local manager
    manager=$(pkg_manager) || return 1

    case "$manager" in
        brew) brew search "$query" ;;
        apt) apt search "$query" ;;
        dnf) dnf search "$query" ;;
        yum) yum search "$query" ;;
        pacman) pacman -Ss "$query" ;;
    esac
}

# Universal package update function
pkg_update() {
    local manager
    manager=$(pkg_manager) || return 1

    _pkg_msg "Updating packages with $manager..."

    case "$manager" in
        brew) brew update && brew upgrade ;;
        apt) sudo apt update && sudo apt upgrade -y ;;
        dnf) sudo dnf upgrade -y ;;
        yum) sudo yum update -y ;;
        pacman) sudo pacman -Syu --noconfirm ;;
    esac
}

# Universal package cleanup function
pkg_cleanup() {
    local manager
    manager=$(pkg_manager) || return 1

    _pkg_msg "Cleaning up packages with $manager..."

    case "$manager" in
        brew)
            brew cleanup
            brew autoremove
            ;;
        apt) sudo apt autoremove -y && sudo apt autoclean ;;
        dnf) sudo dnf autoremove -y && sudo dnf clean all ;;
        yum) sudo yum autoremove -y && sudo yum clean all ;;
        pacman)
            sudo pacman -Rns $(pacman -Qtdq) 2>/dev/null || true
            sudo pacman -Sc --noconfirm
            ;;
    esac
}
