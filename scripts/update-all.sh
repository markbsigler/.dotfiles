#!/usr/bin/env bash
# Update all package managers and tools
# Cross-platform update script for macOS and Linux

set -euo pipefail

# Colors for output
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly CYAN='\033[0;36m'
readonly NC='\033[0m' # No Color

# Configuration
DOTFILES_DIR="${DOTFILES_DIR:-$HOME/.dotfiles}"
VERBOSE=false
DRY_RUN=false

# Logging functions
info() { echo -e "${BLUE}ℹ️  $*${NC}"; }
success() { echo -e "${GREEN}✅ $*${NC}"; }
warning() { echo -e "${YELLOW}⚠️  $*${NC}"; }
error() { echo -e "${RED}❌ $*${NC}"; }
section() { echo -e "${CYAN}━━━ $* ━━━${NC}"; }

# Check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Show help
show_help() {
    cat << EOF
Update All - Cross-Platform Package & Tool Updater

Updates system packages, language version managers, and development tools.

USAGE:
    $0 [OPTIONS]

OPTIONS:
    -h, --help          Show this help message
    -v, --verbose       Verbose output
    -d, --dry-run       Show what would be updated without making changes
    --skip-system       Skip system package managers (brew/apt/etc)
    --skip-plugins      Skip zsh plugins update
    --skip-vim          Skip vim plugins update
    --skip-vms          Skip version managers update

WHAT GETS UPDATED:
    System:
      - Homebrew (macOS, and Linux when installed)
      - APT (Ubuntu/Debian)
      - DNF (Fedora/RHEL)
      - Pacman (Arch Linux)

    Development Tools:
      - ZSH plugins
      - Vim/Neovim plugins
      - Version managers (nvm, pyenv, rbenv, rustup)

    Dotfiles:
      - Git repository pull (if remote configured)

EXAMPLES:
    $0                      # Update everything
    $0 --verbose            # Show detailed output
    $0 --skip-system        # Update only plugins and VMs
    $0 --dry-run            # Preview updates without applying

EOF
}

# Parse arguments
SKIP_SYSTEM=false
SKIP_PLUGINS=false
SKIP_VIM=false
SKIP_VMS=false

while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            show_help
            exit 0
            ;;
        -v|--verbose)
            VERBOSE=true
            shift
            ;;
        -d|--dry-run)
            DRY_RUN=true
            shift
            ;;
        --skip-system)
            SKIP_SYSTEM=true
            shift
            ;;
        --skip-plugins)
            SKIP_PLUGINS=true
            shift
            ;;
        --skip-vim)
            SKIP_VIM=true
            shift
            ;;
        --skip-vms)
            SKIP_VMS=true
            shift
            ;;
        *)
            error "Unknown option: $1"
            show_help
            exit 1
            ;;
    esac
done

# Detect OS
detect_os() {
    case "$(uname -s)" in
        Darwin*) echo "macos" ;;
        Linux*) echo "linux" ;;
        *) echo "unknown" ;;
    esac
}

# Update Homebrew packages (macOS, and Linux when Homebrew is installed)
update_homebrew() {
    info "Updating Homebrew..."
    if [[ "$DRY_RUN" == false ]]; then
        brew update
    else
        info "DRY RUN: Would run 'brew update'"
    fi

    info "Upgrading Homebrew packages..."
    if [[ "$DRY_RUN" == false ]]; then
        brew upgrade
        success "Homebrew packages upgraded"
    else
        brew outdated
        info "DRY RUN: Would run 'brew upgrade'"
    fi

    info "Cleaning up Homebrew..."
    if [[ "$DRY_RUN" == false ]]; then
        brew cleanup
    else
        info "DRY RUN: Would run 'brew cleanup'"
    fi

    success "Homebrew update complete"
}

# Succeed when Homebrew is usable on Linux, activating an existing installation
# that is not on PATH (this script may run from a non-login shell)
activate_linuxbrew() {
    local prefix
    command_exists brew && return 0
    for prefix in /home/linuxbrew/.linuxbrew "$HOME/.linuxbrew"; do
        if [[ -x "$prefix/bin/brew" ]]; then
            eval "$("$prefix/bin/brew" shellenv)"
            return 0
        fi
    done
    return 1
}

# Update system packages
update_system() {
    if [[ "$SKIP_SYSTEM" == true ]]; then
        warning "Skipping system package updates"
        return 0
    fi
    
    section "System Package Updates"
    local os
    os=$(detect_os)
    
    case "$os" in
        macos)
            if command_exists brew; then
                update_homebrew
            else
                warning "Homebrew not found"
            fi
            ;;
        linux)
            # Detect Linux distro
            if [[ -f /etc/os-release ]]; then
                local distro
                distro=$(awk -F= '/^ID=/{gsub(/"/,"",$2); print $2}' /etc/os-release)
                
                case "$distro" in
                    ubuntu|debian)
                        if command_exists apt; then
                            info "Updating APT..."
                            if [[ "$DRY_RUN" == false ]]; then
                                sudo apt update
                            else
                                info "DRY RUN: Would run 'sudo apt update'"
                            fi
                            
                            info "Upgrading APT packages..."
                            if [[ "$DRY_RUN" == false ]]; then
                                sudo apt upgrade -y
                            else
                                info "DRY RUN: Would run 'sudo apt upgrade -y'"
                            fi
                            
                            info "Cleaning up APT..."
                            if [[ "$DRY_RUN" == false ]]; then
                                sudo apt autoremove -y
                            else
                                info "DRY RUN: Would run 'sudo apt autoremove -y'"
                            fi
                            
                            success "APT update complete"
                        fi
                        ;;
                    fedora|rhel|centos)
                        if command_exists dnf; then
                            info "Updating DNF..."
                            if [[ "$DRY_RUN" == false ]]; then
                                sudo dnf upgrade -y
                            else
                                info "DRY RUN: Would run 'sudo dnf upgrade -y'"
                            fi
                            success "DNF update complete"
                        elif command_exists yum; then
                            info "Updating YUM..."
                            if [[ "$DRY_RUN" == false ]]; then
                                sudo yum update -y
                            else
                                info "DRY RUN: Would run 'sudo yum update -y'"
                            fi
                            success "YUM update complete"
                        fi
                        ;;
                    arch|manjaro)
                        if command_exists pacman; then
                            info "Updating Pacman..."
                            if [[ "$DRY_RUN" == false ]]; then
                                sudo pacman -Syu --noconfirm
                            else
                                info "DRY RUN: Would run 'sudo pacman -Syu'"
                            fi
                            success "Pacman update complete"
                        fi
                        ;;
                    *)
                        warning "Unknown Linux distro: $distro"
                        ;;
                esac
            fi

            if activate_linuxbrew; then
                update_homebrew
            fi
            ;;
        *)
            warning "Unknown OS: $os"
            ;;
    esac
    echo
}

# Update ZSH plugins
update_zsh_plugins() {
    if [[ "$SKIP_PLUGINS" == true ]]; then
        warning "Skipping ZSH plugins update"
        return 0
    fi
    
    section "ZSH Plugins Update"
    local plugin_dir="$HOME/.local/share/zsh/plugins"
    
    if [[ ! -d "$plugin_dir" ]]; then
        warning "ZSH plugins directory not found: $plugin_dir"
        return 0
    fi
    
    local updated=0
    local failed=0
    
    for plugin in "$plugin_dir"/*; do
        if [[ -d "$plugin/.git" ]]; then
            local plugin_name
            plugin_name=$(basename "$plugin")
            info "Updating $plugin_name..."
            
            if [[ "$DRY_RUN" == false ]]; then
                if (cd "$plugin" && git pull --quiet); then
                    success "$plugin_name updated"
                    updated=$((updated + 1))
                else
                    error "$plugin_name failed to update"
                    failed=$((failed + 1))
                fi
            else
                info "DRY RUN: Would update $plugin_name"
                updated=$((updated + 1))
            fi
        fi
    done
    
    if [[ $updated -gt 0 ]]; then
        success "Updated $updated ZSH plugin(s)"
    fi
    if [[ $failed -gt 0 ]]; then
        warning "$failed ZSH plugin(s) failed to update"
        return 1
    fi
    echo
}

# Update Vim/Neovim plugins
update_vim_plugins() {
    if [[ "$SKIP_VIM" == true ]]; then
        warning "Skipping Vim plugins update"
        return 0
    fi
    
    section "Vim/Neovim Plugins Update"
    
    if command_exists nvim && [[ -f "$HOME/.config/nvim/init.vim" ]]; then
        info "Updating Neovim plugins..."
        if [[ "$DRY_RUN" == false ]]; then
            if ! nvim +PlugUpdate +qall 2>/dev/null; then
                warning "Neovim plugin update failed"
                return 1
            fi
            success "Neovim plugins updated"
        else
            info "DRY RUN: Would run 'nvim +PlugUpdate +qall'"
        fi
    elif command_exists vim && [[ -f "$HOME/.vimrc" ]]; then
        info "Updating Vim plugins..."
        if [[ "$DRY_RUN" == false ]]; then
            if ! vim +PlugUpdate +qall 2>/dev/null; then
                warning "Vim plugin update failed"
                return 1
            fi
            success "Vim plugins updated"
        else
            info "DRY RUN: Would run 'vim +PlugUpdate +qall'"
        fi
    else
        warning "Vim/Neovim not configured"
    fi
    echo
}

# Update version managers
update_version_managers() {
    if [[ "$SKIP_VMS" == true ]]; then
        warning "Skipping version managers update"
        return 0
    fi
    
    section "Version Managers Update"
    local failed=0
    
    # Update NVM
    if [[ -d "$HOME/.nvm" ]]; then
        info "Updating NVM..."
        if [[ "$DRY_RUN" == false ]]; then
            if (cd "$HOME/.nvm" && git pull --quiet); then
                success "NVM updated"
            else
                warning "NVM update failed"
                failed=1
            fi
        else
            info "DRY RUN: Would update NVM"
        fi
    fi
    
    # Update pyenv
    if [[ -d "$HOME/.pyenv" ]]; then
        info "Updating pyenv..."
        if [[ "$DRY_RUN" == false ]]; then
            if (cd "$HOME/.pyenv" && git pull --quiet); then
                success "pyenv updated"
            else
                warning "pyenv update failed"
                failed=1
            fi
        else
            info "DRY RUN: Would update pyenv"
        fi
    fi
    
    # Update rbenv
    if [[ -d "$HOME/.rbenv" ]]; then
        info "Updating rbenv..."
        if [[ "$DRY_RUN" == false ]]; then
            if (cd "$HOME/.rbenv" && git pull --quiet); then
                success "rbenv updated"
            else
                warning "rbenv update failed"
                failed=1
            fi
            if [[ -d "$HOME/.rbenv/plugins/ruby-build" ]]; then
                if (cd "$HOME/.rbenv/plugins/ruby-build" && git pull --quiet); then
                    success "ruby-build updated"
                else
                    warning "ruby-build update failed"
                    failed=1
                fi
            fi
        else
            info "DRY RUN: Would update rbenv"
        fi
    fi
    
    # Update rustup
    if command_exists rustup; then
        info "Updating Rust toolchain..."
        if [[ "$DRY_RUN" == false ]]; then
            if rustup update; then
                success "Rust updated"
            else
                warning "Rust update failed"
                failed=1
            fi
        else
            info "DRY RUN: Would run 'rustup update'"
        fi
    fi
    echo
    return "$failed"
}

# Update dotfiles repository
update_dotfiles() {
    section "Dotfiles Repository"
    
    if [[ -d "$DOTFILES_DIR/.git" ]]; then
        info "Checking dotfiles repository..."
        
        local remotes
        remotes=$(git -C "$DOTFILES_DIR" remote 2>/dev/null || true)
        if grep -q origin <<<"$remotes"; then
            if [[ "$DRY_RUN" == false ]]; then
                info "Pulling latest changes..."
                if git -C "$DOTFILES_DIR" pull; then
                    success "Dotfiles updated"
                else
                    warning "Dotfiles update failed"
                    return 1
                fi
            else
                info "DRY RUN: Would run 'git pull' in $DOTFILES_DIR"
            fi
        else
            warning "No remote configured for dotfiles repository"
        fi
        
        # Show status
        if [[ "$VERBOSE" == true ]]; then
            info "Dotfiles status:"
            git -C "$DOTFILES_DIR" status --short
        fi
    else
        warning "Dotfiles directory is not a git repository"
    fi
    echo
}

# Main function
main() {
    echo
    info "🔄 Starting system update..."
    if [[ "$DRY_RUN" == true ]]; then
        warning "DRY RUN MODE - No changes will be made"
    fi
    echo
    
    local failed=0
    update_system || failed=1
    update_zsh_plugins || failed=1
    update_vim_plugins || failed=1
    update_version_managers || failed=1
    update_dotfiles || failed=1
    if [[ "$failed" -ne 0 ]]; then
        error "One or more updates failed"
        return 1
    fi
    
    section "Update Complete!"
    success "All updates finished"
    echo
    info "To apply shell changes, run: source ~/.zshrc"
    echo
}

# Run main function
main

