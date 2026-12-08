#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
ORIGIN="$REPO_DIR/skills/work/origin.sh"
fixture_new
is() { [ "$2" = "$3" ] && pass "$1" || { fail "$1"; printf '     want:\n%s\n     got:\n%s\n' "$3" "$2"; }; }
c="$FIX/checkout"; fixture_repo "$c"
reads() {
  git -C "$c" remote remove origin 2>/dev/null
  git -C "$c" remote add origin "$2"
  is "$1" "$(bash "$ORIGIN" "$c" 2>&1)" "$3"
}

reads "https URL" https://github.com/QNeih/skills.git "host: github.com
owner: QNeih
repo: QNeih/skills
github: yes"
reads "scp-like URL" git@github.com:Org/beta.git "host: github.com
owner: Org
repo: Org/beta
github: yes"
reads "host in upper case, no .git, a slash at the end" https://GitHub.com/QNeih/local/ "host: github.com
owner: QNeih
repo: QNeih/local
github: yes"
reads "ssh URL with user and port" ssh://git@gitlab.example.com:2222/team/local.git "host: gitlab.example.com
owner: team
repo: team/local
github: no"
reads "https URL with user, path of four parts" https://acme-corp@dev.azure.com/acme-corp/Shop/_git/shop "host: dev.azure.com
owner: acme-corp
repo: _git/shop
github: no"
reads "scp-like URL without a user: an SSH alias" gh-work:acme-corp/shop.git "host: gh-work
owner: acme-corp
repo: acme-corp/shop
github: no"
reads "SSH alias with github.com in its name" git@github.com-work:acme-corp/shop.git "host: github.com-work
owner: acme-corp
repo: acme-corp/shop
github: no"
reads "another host under github.com's name" ssh://git@ssh.github.com:443/QNeih/skills.git "host: ssh.github.com
owner: QNeih
repo: QNeih/skills
github: no"
reads "scp-like URL with an absolute path" git@git.example.com:/srv/team/app.git "host: git.example.com
owner: srv
repo: team/app
github: no"
reads "path of one part: neither owner nor repo" https://git.example.com/solo.git "host: git.example.com
github: no"
reads "local path: the path is the host, no owner" "$FIX/github.com/app.git" "host: $FIX/github.com/app.git
repo: github.com/app
github: no"
reads "file URL: the path is the host" file:///srv/git/local.git "host: /srv/git/local.git
repo: git/local
github: no"
reads "Windows drive path: a path, not a host named C" C:/Users/q/app.git "host: $(shell_path C:/Users/q/app.git)
repo: q/app
github: no"

git -C "$c" remote set-url origin https://github.com/QNeih/skills.git
mkdir -p "$c/src/deep"
expect "no DIR: the current folder, also a subfolder" "$(cd "$c/src/deep" && bash "$ORIGIN")" "repo: QNeih/skills"
fixture_worktree "$c" 7
expect "a worktree reads the checkout's origin" "$(bash "$ORIGIN" "$c/.claude/worktrees/7")" "repo: QNeih/skills"

git -C "$c" config url."$FIX/elsewhere/".insteadOf https://github.com/QNeih/
expect "a rewritten URL is read as git uses it" "$(bash "$ORIGIN" "$c")" "host: $FIX/elsewhere/skills.git"

git -C "$c" remote remove origin
out=$(bash "$ORIGIN" "$c"); rc=$?
is "no origin: none with the reason" "$out" "host: none
reason: the checkout of $c has no origin"
[ $rc -eq 0 ] && pass "no origin: exit 0" || fail "no origin: exit 0, got $rc"
mkdir -p "$FIX/plain"
is "no git checkout: none with the reason" "$(bash "$ORIGIN" "$FIX/plain")" "host: none
reason: $FIX/plain is in no git checkout"
is "missing folder: none with the reason" "$(bash "$ORIGIN" "$FIX/nope")" "host: none
reason: folder $FIX/nope not found"

done_testing
