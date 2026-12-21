# Dotfiles

My dotfiles, managed by [chezmoi](https://www.chezmoi.io/) and applied on both macOS and Linux machines.

## Bootstrap

```sh
gh auth login && gh auth setup-git
chezmoi init --apply marc-mrt/dotfiles
```
