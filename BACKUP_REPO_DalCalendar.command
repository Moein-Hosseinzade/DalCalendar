#!/bin/zsh
set -eu

# Run from the script's directory (project root)
cd "${0:A:h}"

dest="BACKUP_REPO_DalCalendar"
mkdir -p "$dest"

rsync -av \
  --exclude='/.git' \
  --exclude='/.gitignore' \
  --exclude='/build/module-cache/' \
  --exclude='/build/old/' \
  --exclude="/$dest/" \
  ./ "$dest/"

echo ""
echo "Backup complete -> $PWD/$dest"

cd "$dest"

# https://github.com/mrkheradmand/BACKUP_DalCalendar.git
git add -A
if git diff --cached --quiet; then
  echo "No changes to commit in $dest."
else
  git commit -m "Backup $(date '+%Y-%m-%d %H:%M:%S')"
fi
git push -u origin master





# cd BACKUP_REPO_DalCalendar
# git init
# git branch -M master
# git remote add origin https://github.com/mrkheradmand/BACKUP_DalCalendar.git
# git add -A
# git commit -m "Initial commit"
# git push -u origin master