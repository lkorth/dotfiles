#!/bin/bash

# symlink dotfiles
ln -s $(pwd)/tmux.conf ~/.tmux.conf
ln -s $(pwd)/zshrc ~/.zshrc
ln -s $(pwd)/vimrc ~/.vimrc
ln -s $(pwd)/gitconfig ~/.gitconfig
ln -s $(pwd)/gitignore ~/.gitignore

# setup .bin directory
rm -rf ~/.bin
mkdir ~/.bin
cp -r bin/* ~/.bin
wget -O ~/.bin/diff-so-fancy https://github.com/so-fancy/diff-so-fancy/releases/download/v1.4.4/diff-so-fancy
chmod +x ~/.bin/diff-so-fancy
git clone https://github.com/zsh-users/zsh-syntax-highlighting.git ~/.bin/zsh-syntax-highlighting

# setup vim
rm -rf ~/.vim
git clone https://github.com/gmarik/Vundle.vim.git ~/.vim/bundle/Vundle.vim
vim +PluginInstall +qall

# setup claude
mkdir -p ~/.claude
ln -sf $(pwd)/claude/statusline.sh ~/.claude/statusline.sh
chmod +x ~/.claude/statusline.sh
python3 -c "
import json, os
path = os.path.expanduser('~/.claude/settings.json')
settings = {}
if os.path.exists(path):
    with open(path) as f:
        try:
            settings = json.load(f)
        except json.JSONDecodeError:
            pass
settings['statusLine'] = {'type': 'command', 'command': '~/.claude/statusline.sh'}
with open(path, 'w') as f:
    json.dump(settings, f, indent=2)
"

# Claude skills kept in claude/skills, linked so that edits in the repo apply at once
mkdir -p ~/.claude/skills
for skill in claude/skills/*/; do
  name=$(basename "$skill")
  rm -rf ~/.claude/skills/"$name"
  ln -s "$(pwd)/claude/skills/$name" ~/.claude/skills/"$name"
done

# Simple English writing plugin (trimmed copy in claude/plugins, no Stop reply check)
if command -v claude >/dev/null; then
  claude plugin marketplace add "$(pwd)/claude"
  claude plugin install simple-english@dotfiles
fi
