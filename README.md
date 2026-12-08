# Ahnaf Rafi's Dotfiles

This repository contains my configuration files. They are used on two
machines:

- Personal desktop: Arch Linux running sway. See
  [setup-instructions-arch.org](./setup-instructions-arch.org).
- Work desktop: Fedora Linux, starting from a minimal installation using
  the Fedora Everything ISO from
  <https://fedoraproject.org/misc/>.
  See [setup-instructions-fedora.org](./setup-instructions-fedora.org)
  and [setup-desktop.sh](./setup-desktop.sh).

## Installation

Ensure git and stow are installed:

- For Arch:

  ```bash
  sudo pacman -S --needed git stow
  ```

- For Fedora:

  ```bash
  sudo dnf install -y git stow
  ```

Back up an existing local dotfiles repository if needed:

```bash
mv $HOME/dotfiles $HOME/dotfiles-bak
```

Clone this repository using

```bash
# SSH:
git clone git@github.com:ahnaf-rafi/dotfiles.git $HOME/dotfiles
# HTTPS:
git clone https://github.com/ahnaf-rafi/dotfiles.git $HOME/dotfiles
```

The local `.stowrc` is set up to stow `$HOME/dotfiles/*` correctly to
the appropriate subdirectories of `$HOME`, skipping repository-only
files (docs, setup scripts, `etc/`). So, the dotfiles can be deployed
using

```bash
cd $HOME/dotfiles
stow .
```

### System files (`etc/`)

Files under `etc/` belong in `/etc`, not `$HOME`, so stow skips them.
Install them by hand, for example:

```bash
sudo install -m 755 -o root -g root \
  $HOME/dotfiles/etc/NetworkManager/dispatcher.d/09-timezone \
  /etc/NetworkManager/dispatcher.d/09-timezone
```

NetworkManager only runs dispatcher scripts owned by root and not
writable by others, so copy rather than symlink.

## Repository structure

```text
~/dotfiles/
├── .config/                       # Stowed; ~/.config/<app>/<symlinks>
├── .local/share/applications/     # Stowed; desktop entries
├── .vim/                          # Stowed; ~/.vim/<symlinks>
├── bin/                           # Stowed; ~/bin/<symlinks>
├── wallpapers/                    # Stowed; ~/wallpapers/<symlinks>
├── etc/                           # Not stowed; copy into /etc by hand
├── .bashrc                        # Symlinked to ~/.bashrc
├── .bash_aliases                  # Symlinked to ~/.bash_aliases
├── .bash_logout                   # Symlinked to ~/.bash_logout
├── .bash_profile                  # Symlinked to ~/.bash_profile
├── .gitignore
├── .stowrc
├── README.md
├── setup-instructions-arch.org    # Arch install notes
├── setup-instructions-fedora.org  # Fedora install notes
├── setup-desktop.sh               # Fedora package/font bootstrap
└── emacs-to-vim-nvim-decouple.md  # Notes on the Emacs -> Vim/Neovim move
```
