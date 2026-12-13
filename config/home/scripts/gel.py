"""gel: one place for git clones, one place for their worktrees.

Clones live in    <repos>/<host>/<path>
Worktrees live in <worktrees>/<host>/<path>/<branch>

Both paths come from the URL of the origin remote, so a repository cloned by
hand, by gel or by ghorg ends up in the same place.

The two roots and the migration settings are read from
$XDG_CONFIG_HOME/gel/config.toml, all keys optional:

  repos = "~/repos"
  worktrees = "~/worktrees"

  [migrate]
  root = "/where/the/old/clones/are"
  exclude = ["dir", "relative/to/root"]

Usage outside a repository:
  gel                    list repositories and their worktrees
  gel REPO               jump to a repository
  gel REPO BRANCH        jump to the worktree of a branch, create it if needed

Usage inside a repository:
  gel                    list the worktrees of this repository
  gel BRANCH             jump to the worktree of a branch, create it if needed
  gel REPO BRANCH        same, for another repository

Commands, valid everywhere:
  gel cd [REPO [BRANCH]] jump, without arguments pick from a list
  gel clone URL          clone into the repository tree and jump there
  gel ls                 list the worktrees of all repositories
  gel rm [-f] [BRANCH]   remove a worktree, and its branch once it is merged
  gel migrate [DIR]      move existing clones into the repository tree

REPO is a full path below the repository tree, any trailing part of it that
is unique (igcommit, sysadmins/igcommit), or a substring.

A new branch starts from the default branch of origin. A branch that exists
only on origin is checked out tracking it.

Jumping needs the shell function of the same name, which changes directory
to whatever this program hands it in GEL_CD_FILE. Without that function the
target directory is printed.
"""

import argparse
import os
import re
import subprocess
import sys

import tomllib

CONFIG_FILE = os.path.join(
    os.environ.get('XDG_CONFIG_HOME', os.path.expanduser('~/.config')),
    'gel',
    'config.toml',
)


def load_config():
    config = {'repos': '~/repos', 'worktrees': '~/worktrees', 'migrate': {}}
    try:
        with open(CONFIG_FILE, 'rb') as handle:
            config.update(tomllib.load(handle))
    except FileNotFoundError:
        pass
    except tomllib.TOMLDecodeError as error:
        sys.exit(f'gel: {CONFIG_FILE}: {error}')
    return config


def root_path(path):
    # git reports physical paths, so the roots are compared in that form
    return os.path.realpath(os.path.expanduser(path))


CONFIG = load_config()
REPOS = root_path(CONFIG['repos'])
WORKTREES = root_path(CONFIG['worktrees'])

SCHEME_URL = re.compile(r'^[a-z+]+://(?:[^@/]+@)?([^:/]+)(?::\d+)?/(.+)$')
SCP_URL = re.compile(r'^(?:[^@/]+@)?([^:/]+):(?!/)(.+)$')


class GelError(Exception):
    pass


def info(message):
    # Lists go to stdout and stay clean for pipes, everything else is here
    print(message, file=sys.stderr)


def git(*args, cwd=None, check=True):
    """Run git silently, return its stdout or None when it failed."""
    proc = subprocess.run(
        ['git', *args], cwd=cwd, text=True, capture_output=True
    )
    if proc.returncode != 0:
        if check:
            raise GelError(proc.stderr.strip() or f'git {args[0]} failed')
        return None
    return proc.stdout.rstrip('\n')


def git_ok(*args, cwd=None):
    return git(*args, cwd=cwd, check=False) is not None


def git_run(*args, cwd=None):
    """Run git with its progress and errors visible, return the status."""
    return subprocess.call(['git', *args], cwd=cwd, stdout=sys.stderr)


def is_below(path, root):
    return os.path.commonpath([path, root]) == root


def jump(path):
    target = os.environ.get('GEL_CD_FILE')
    if target:
        with open(target, 'w') as handle:
            handle.write(path)
    else:
        print(path)


def url_to_relpath(url):
    """Map a remote URL to <host>/<path>, the layout of both trees."""
    match = SCHEME_URL.match(url) or SCP_URL.match(url)
    if not match:
        raise GelError(f'cannot derive a path from the URL {url}')
    host, path = match.groups()
    path = path.strip('/')
    if path.endswith('.git'):
        path = path[:-4]
    parts = [host.lower(), *path.split('/')]
    if any(part in ('', '.', '..') for part in parts):
        raise GelError(f'cannot derive a path from the URL {url}')
    return os.path.join(*parts)


def find_checkouts(root, depth, skip=(), hidden=True):
    """Directories below root that hold a .git entry.

    A checkout is not searched further, so submodules and vendored clones
    inside it are left alone. Without hidden, directories whose name starts
    with a dot are not entered.
    """
    found = []

    def walk(path, left):
        if os.path.lexists(os.path.join(path, '.git')):
            found.append(path)
            return
        if left == 0:
            return
        try:
            with os.scandir(path) as entries:
                subdirs = [
                    entry.path
                    for entry in entries
                    if entry.is_dir(follow_symlinks=False)
                ]
        except OSError:
            return
        for subdir in sorted(subdirs):
            if subdir in skip:
                continue
            if not hidden and os.path.basename(subdir).startswith('.'):
                continue
            walk(subdir, left - 1)

    walk(root, depth)
    return found


def all_repos():
    """Every repository of the tree, as a path relative to it."""
    return [os.path.relpath(path, REPOS) for path in find_checkouts(REPOS, 8)]


def exact_matches(query, repos):
    if query in repos:
        return [query]
    return [repo for repo in repos if repo.endswith('/' + query)]


def short_names(repos):
    """For each repository the shortest trailing path no other one shares."""
    counts = {}
    for repo in repos:
        parts = repo.split('/')
        for start in range(len(parts)):
            tail = '/'.join(parts[start:])
            counts[tail] = counts.get(tail, 0) + 1
    names = []
    for repo in repos:
        parts = repo.split('/')
        for start in range(len(parts) - 1, -1, -1):
            tail = '/'.join(parts[start:])
            if counts[tail] == 1:
                names.append(tail)
                break
    return names


def pick(choices, query=''):
    """Let fzf choose one of the lines, None when nothing was chosen."""
    if not sys.stderr.isatty():
        raise GelError('ambiguous, one of:\n  ' + '\n  '.join(choices))
    try:
        proc = subprocess.run(
            ['fzf', '--select-1', '--query', query],
            input='\n'.join(choices),
            text=True,
            stdout=subprocess.PIPE,
        )
    except FileNotFoundError:
        raise GelError('ambiguous, one of:\n  ' + '\n  '.join(choices))
    if proc.returncode != 0:
        return None
    return proc.stdout.strip()


def resolve_repo(query):
    """Directory of the repository a name stands for."""
    repos = all_repos()
    matches = exact_matches(query, repos)
    if not matches:
        matches = [repo for repo in repos if query.lower() in repo.lower()]
    if not matches:
        raise GelError(f'no repository matches {query}')
    choice = matches[0] if len(matches) == 1 else pick(matches, query)
    if choice is None:
        sys.exit(130)
    return os.path.join(REPOS, choice)


def worktrees(repo_dir):
    """Checkouts of a repository, the main one first."""
    out = git('worktree', 'list', '--porcelain', cwd=repo_dir)
    trees = []
    for block in out.split('\n\n'):
        tree = {'branch': None}
        for line in block.splitlines():
            key, _, value = line.partition(' ')
            if key == 'worktree':
                tree['path'] = value
            elif key == 'branch':
                tree['branch'] = value.removeprefix('refs/heads/')
        if 'path' in tree:
            trees.append(tree)
    return trees


def has_linked_worktrees(repo_dir):
    # Read from disk, because asking git for every repository of the tree
    # costs a process each.
    admin = os.path.join(repo_dir, '.git', 'worktrees')
    return os.path.isdir(admin) and bool(os.listdir(admin))


def current_repo():
    """Main checkout of the repository the working directory is in."""
    inside = git('rev-parse', '--is-inside-work-tree', check=False)
    if inside != 'true':
        return None
    return worktrees(None)[0]['path']


def repo_relpath(repo_dir):
    """<host>/<path> of a repository, which names its worktree directory."""
    if is_below(repo_dir, REPOS):
        return os.path.relpath(repo_dir, REPOS)
    url = git(
        'config', '--get', 'remote.origin.url', cwd=repo_dir, check=False
    )
    if not url:
        raise GelError(
            f'{repo_dir} is outside {REPOS} and has no origin remote'
            ' to derive a worktree path from'
        )
    return url_to_relpath(url)


def known_branches(repo_dir):
    """Local branches and those of origin, as of the last fetch."""
    out = git(
        'for-each-ref',
        '--format=%(refname)',
        'refs/heads',
        'refs/remotes/origin',
        cwd=repo_dir,
        check=False,
    )
    names = set()
    for ref in (out or '').splitlines():
        name = ref.removeprefix('refs/heads/')
        name = name.removeprefix('refs/remotes/origin/')
        if name != 'HEAD':
            names.add(name)
    return sorted(names)


def fetch(repo_dir):
    if not git_ok('config', '--get', 'remote.origin.url', cwd=repo_dir):
        return
    if git_run('fetch', '--prune', '--quiet', 'origin', cwd=repo_dir) != 0:
        info('gel: fetch failed, going on with the refs already here')


def default_base(repo_dir):
    """Start point of a new branch: the default branch, as origin has it."""
    proc = subprocess.run(
        ['git-default-branch'], cwd=repo_dir, text=True, capture_output=True
    )
    name = proc.stdout.strip()
    if proc.returncode != 0 or not name:
        raise GelError(f'cannot tell the default branch of {repo_dir}')
    remote = f'refs/remotes/origin/{name}'
    if git_ok('show-ref', '--verify', '--quiet', remote, cwd=repo_dir):
        return f'origin/{name}'
    return name


def open_branch(repo_dir, branch):
    """Directory where a branch is checked out, created when there is none."""
    for tree in worktrees(repo_dir):
        if tree['branch'] == branch:
            return tree['path']
    if not git_ok('check-ref-format', '--branch', branch):
        raise GelError(f'{branch} is not a valid branch name')

    path = os.path.join(
        WORKTREES, repo_relpath(repo_dir), branch.replace('/', '-')
    )
    if os.path.lexists(path):
        raise GelError(f'{path} exists and does not hold {branch}')

    fetch(repo_dir)
    local = f'refs/heads/{branch}'
    remote = f'refs/remotes/origin/{branch}'
    if git_ok('show-ref', '--verify', '--quiet', local, cwd=repo_dir):
        args = [path, branch]
        origin = 'existing local branch'
    elif git_ok('show-ref', '--verify', '--quiet', remote, cwd=repo_dir):
        args = ['--track', '-b', branch, path, f'origin/{branch}']
        origin = f'tracking origin/{branch}'
    else:
        base = default_base(repo_dir)
        # Untracked, so the first push creates a remote branch of the same
        # name and does not aim at the default branch.
        args = ['--no-track', '-b', branch, path, base]
        origin = f'new branch from {base}'

    os.makedirs(os.path.dirname(path), exist_ok=True)
    if git_run('worktree', 'add', '--quiet', *args, cwd=repo_dir) != 0:
        raise GelError(f'could not create the worktree {path}')
    info(f'gel: {branch} ({origin})')
    return path


def describe(path):
    """Short state of a checkout: changes, distance to its upstream."""
    out = git('status', '--porcelain=v2', '--branch', cwd=path, check=False)
    if out is None:
        return 'unreadable'
    dirty = False
    upstream = False
    distance = None
    for line in out.splitlines():
        if line.startswith('# branch.upstream'):
            upstream = True
        elif line.startswith('# branch.ab'):
            ahead, behind = line.split()[2:4]
            distance = (int(ahead), -int(behind))
        elif not line.startswith('#'):
            dirty = True
    notes = ['dirty' if dirty else 'clean']
    if not upstream:
        notes.append('no upstream')
    elif distance is None:
        notes.append('upstream gone')
    else:
        if distance[0]:
            notes.append(f'{distance[0]} ahead')
        if distance[1]:
            notes.append(f'{distance[1]} behind')
    return ', '.join(notes)


def print_rows(rows):
    """Print tuples as aligned columns, the last one unpadded."""
    if not rows:
        return
    widths = [
        max(len(row[column]) for row in rows)
        for column in range(len(rows[0]) - 1)
    ]
    for row in rows:
        cells = [cell.ljust(width) for cell, width in zip(row, widths)]
        print('  '.join(cells + [row[-1]]))


def list_everything():
    repos = all_repos()
    if not repos:
        info(f'gel: no repositories below {REPOS}')
    for repo in repos:
        print(repo)
        repo_dir = os.path.join(REPOS, repo)
        if not has_linked_worktrees(repo_dir):
            continue
        print_rows(
            [
                ('   ', tree['branch'] or 'detached', describe(tree['path']))
                for tree in worktrees(repo_dir)[1:]
            ]
        )


def list_repo(repo_dir):
    here = git('rev-parse', '--show-toplevel', check=False)
    print_rows(
        [
            (
                '*' if tree['path'] == here else ' ',
                tree['branch'] or 'detached',
                describe(tree['path']),
                tree['path'],
            )
            for tree in worktrees(repo_dir)
        ]
    )


def cmd_ls(argv):
    rows = []
    for repo in all_repos():
        repo_dir = os.path.join(REPOS, repo)
        if not has_linked_worktrees(repo_dir):
            continue
        for tree in worktrees(repo_dir)[1:]:
            rows.append(
                (repo, tree['branch'] or 'detached', describe(tree['path']))
            )
    print_rows(rows)


def cmd_cd(argv):
    if len(argv) > 2:
        raise GelError('usage: gel cd [REPO [BRANCH]]')
    if len(argv) == 2:
        jump(open_branch(resolve_repo(argv[0]), argv[1]))
        return
    if len(argv) == 1:
        jump(resolve_repo(argv[0]))
        return

    targets = {}
    for repo in all_repos():
        repo_dir = os.path.join(REPOS, repo)
        targets[repo] = repo_dir
        if has_linked_worktrees(repo_dir):
            for tree in worktrees(repo_dir)[1:]:
                label = f'{repo} @ {tree["branch"] or "detached"}'
                targets[label] = tree['path']
    if not targets:
        raise GelError(f'no repositories below {REPOS}')
    try:
        proc = subprocess.run(
            ['fzf'],
            input='\n'.join(targets),
            text=True,
            stdout=subprocess.PIPE,
        )
    except FileNotFoundError:
        raise GelError('picking from a list needs fzf')
    if proc.returncode != 0:
        sys.exit(130)
    jump(targets[proc.stdout.strip()])


def cmd_clone(argv):
    if len(argv) != 1:
        raise GelError('usage: gel clone URL')
    url = argv[0]
    path = os.path.join(REPOS, url_to_relpath(url))
    if os.path.lexists(path):
        info(f'gel: already cloned at {path}')
    else:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if git_run('clone', url, path) != 0:
            raise GelError(f'could not clone {url}')
    jump(path)


def is_merged(repo_dir, branch, base):
    """Whether base holds the changes of branch, squashed or not."""
    if git_ok('merge-base', '--is-ancestor', branch, base, cwd=repo_dir):
        return True
    fork = git('merge-base', base, branch, cwd=repo_dir, check=False)
    if not fork:
        return False
    # A squash merge leaves no ancestry behind. Folding the branch into one
    # throwaway commit on its fork point gives a patch that git cherry can
    # look for in base. Unsigned, a signature would ask for the key.
    squashed = git(
        'commit-tree',
        '--no-gpg-sign',
        f'{branch}^{{tree}}',
        '-p',
        fork,
        '-m',
        'gel',
        cwd=repo_dir,
        check=False,
    )
    if not squashed:
        return False
    verdict = git('cherry', base, squashed, cwd=repo_dir, check=False)
    return bool(verdict) and verdict.startswith('-')


def prune_empty_dirs(path, root):
    """Remove empty directories from path upwards, root itself stays."""
    while path != root and is_below(path, root):
        try:
            os.rmdir(path)
        except OSError:
            return
        path = os.path.dirname(path)


def cmd_rm(argv):
    parser = argparse.ArgumentParser(
        prog='gel rm',
        description='Remove a worktree. Its branch goes too once the'
        ' default branch of origin holds its changes.',
    )
    parser.add_argument(
        'branch',
        nargs='?',
        help='branch of the worktree, default: the worktree you are in',
    )
    parser.add_argument(
        '-f',
        '--force',
        action='store_true',
        help='remove a worktree with uncommitted changes and delete'
        ' its branch even when it is not merged',
    )
    args = parser.parse_args(argv)

    repo_dir = current_repo()
    if not repo_dir:
        raise GelError('rm works on the repository you are in')
    main, *linked = worktrees(repo_dir)
    if args.branch:
        if main['branch'] == args.branch:
            raise GelError(f'{args.branch} is in the main checkout')
        found = [tree for tree in linked if tree['branch'] == args.branch]
    else:
        here = git('rev-parse', '--show-toplevel')
        found = [tree for tree in linked if tree['path'] == here]
        if not found:
            raise GelError('this is the main checkout, name a branch')
    if not found:
        raise GelError(f'no worktree holds {args.branch}')
    target = found[0]
    inside = is_below(os.getcwd(), target['path'])

    force = ['--force'] if args.force else []
    status = git_run(
        'worktree', 'remove', *force, target['path'], cwd=repo_dir
    )
    if status != 0:
        sys.exit(status)
    prune_empty_dirs(os.path.dirname(target['path']), WORKTREES)

    branch = target['branch']
    if branch:
        fetch(repo_dir)
        base = default_base(repo_dir)
        if args.force or is_merged(repo_dir, branch, base):
            git('branch', '-D', branch, cwd=repo_dir)
            info(f'gel: removed the worktree and the branch {branch}')
        else:
            info(
                f'gel: removed the worktree, kept the branch {branch}:'
                f' not merged into {base}'
            )
    if inside:
        jump(repo_dir)


def plan_migration(root, depth, excludes, hidden):
    """Decide for every clone below root where it goes, or why it stays."""
    skip = {REPOS, WORKTREES}
    for exclude in excludes:
        skip.add(os.path.normpath(os.path.join(root, exclude)))

    moves = []
    skipped = []
    for path in find_checkouts(root, depth, skip, hidden):
        if path == root:
            continue
        if not os.path.isdir(os.path.join(path, '.git')):
            skipped.append((path, 'a worktree or submodule, not a clone'))
            continue
        url = git(
            'config', '--get', 'remote.origin.url', cwd=path, check=False
        )
        if not url:
            skipped.append((path, 'no origin remote'))
            continue
        try:
            dest = os.path.join(REPOS, url_to_relpath(url))
        except GelError as error:
            skipped.append((path, str(error)))
            continue

        notes = [describe(path)]
        branch = git('branch', '--show-current', cwd=path, check=False)
        notes.insert(0, branch or 'detached')
        stashes = git('stash', 'list', cwd=path, check=False)
        if stashes:
            notes.append(f'{len(stashes.splitlines())} stashed')
        if has_linked_worktrees(path):
            notes.append('has worktrees, repaired after the move')
        moves.append(
            {
                'src': path,
                'dest': dest,
                'notes': notes,
                'problem': None,
            }
        )

    by_dest = {}
    for move in moves:
        by_dest.setdefault(move['dest'], []).append(move)
    for move in moves:
        parent = os.path.dirname(move['dest'])
        while not os.path.isdir(parent):
            parent = os.path.dirname(parent)
        if os.path.lexists(move['dest']):
            move['problem'] = 'destination exists'
        elif len(by_dest[move['dest']]) > 1:
            move['problem'] = 'several clones of the same origin'
        elif os.stat(parent).st_dev != os.stat(move['src']).st_dev:
            # A rename is atomic and keeps every byte of the clone, a move
            # across filesystems is a copy followed by a delete.
            move['problem'] = 'destination is on another filesystem'
    return moves, skipped


def cmd_migrate(argv):
    parser = argparse.ArgumentParser(
        prog='gel migrate',
        description='Move existing clones to the place their origin URL'
        ' gives them. A clone is renamed as a whole, so uncommitted'
        ' changes, stashes and local branches move with it. Without'
        ' --apply only the plan is printed.',
    )
    settings = CONFIG['migrate']
    parser.add_argument(
        'root',
        nargs='?',
        default=settings.get('root'),
        help='directory to search, default: migrate.root of the config',
    )
    parser.add_argument(
        '--apply',
        action='store_true',
        help='move, provided the plan has no problem at all',
    )
    parser.add_argument(
        '--exclude',
        action='append',
        default=[],
        metavar='DIR',
        help='directory to leave alone, relative to the root, repeatable,'
        ' added to migrate.exclude of the config',
    )
    parser.add_argument(
        '--only-failed',
        action='store_true',
        help='list only the clones that have a problem',
    )
    parser.add_argument(
        '--hidden',
        action='store_true',
        help='also search directories whose name starts with a dot, where'
        ' tools keep clones of their own (virtualenvs, caches)',
    )
    parser.add_argument(
        '--depth',
        type=int,
        default=4,
        help='how many levels below the root are searched (default: 4)',
    )
    args = parser.parse_args(argv)
    if not args.root:
        raise GelError(
            f'name a directory, or set migrate.root in {CONFIG_FILE}'
        )
    root = root_path(args.root)

    moves, skipped = plan_migration(
        root,
        args.depth,
        [*settings.get('exclude', []), *args.exclude],
        args.hidden,
    )
    problems = [move for move in moves if move['problem']]
    if not args.only_failed:
        for path, reason in skipped:
            print(f'skip  {path}: {reason}')
        for move in moves:
            if not move['problem']:
                print(f'move  {move["src"]}  [{", ".join(move["notes"])}]')
                print(f'      {move["dest"]}')

    # Clones that fail for the same destination are printed as one block,
    # with their state next to each, which is what picking one to keep needs.
    failed = {}
    for move in problems:
        failed.setdefault((move['dest'], move['problem']), []).append(move)
    for (dest, problem), group in failed.items():
        print(f'FAIL  {dest}: {problem}')
        width = max(len(move['src']) for move in group)
        for move in group:
            notes = ', '.join(move['notes'])
            print(f'      {move["src"].ljust(width)}  [{notes}]')
    print(
        f'{len(moves) - len(problems)} to move, {len(skipped)} skipped,'
        f' {len(problems)} with problems'
    )

    if not args.apply:
        print('Nothing was moved, --apply does it.')
        return
    if problems:
        raise GelError('the plan has problems, nothing was moved')

    for done, move in enumerate(moves):
        try:
            os.makedirs(os.path.dirname(move['dest']), exist_ok=True)
            os.rename(move['src'], move['dest'])
        except OSError as error:
            raise GelError(
                f'stopped at {move["src"]} after {done} moves: {error}'
            )
        if has_linked_worktrees(move['dest']):
            # Main checkout and worktrees name each other by absolute path
            git_run('worktree', 'repair', cwd=move['dest'])
        prune_empty_dirs(os.path.dirname(move['src']), root)
    print(f'Moved {len(moves)} clones.')


COMMANDS = {
    'cd': cmd_cd,
    'clone': cmd_clone,
    'ls': cmd_ls,
    'migrate': cmd_migrate,
    'rm': cmd_rm,
}


def branches_of(query):
    matches = exact_matches(query, all_repos())
    if len(matches) != 1:
        return []
    return known_branches(os.path.join(REPOS, matches[0]))


def complete(prior):
    """Print what fits after the words typed so far, for the completion."""
    prior = [word for word in prior if not word.startswith('-')]
    repo_dir = current_repo()
    names = []
    if not prior:
        if repo_dir:
            names = known_branches(repo_dir)
        else:
            names = short_names(all_repos())
    elif prior[0] == 'cd':
        if len(prior) == 1:
            names = short_names(all_repos())
        elif len(prior) == 2:
            names = branches_of(prior[1])
    elif prior[0] == 'rm':
        if repo_dir and len(prior) == 1:
            names = [
                tree['branch']
                for tree in worktrees(repo_dir)[1:]
                if tree['branch']
            ]
    elif prior[0] not in COMMANDS and len(prior) == 1:
        names = branches_of(prior[0])
    if names:
        print('\n'.join(names))


def open_here(repo_dir, name):
    """One word inside a repository: a branch, unless only a repository
    carries that name."""
    if name not in known_branches(repo_dir):
        matches = exact_matches(name, all_repos())
        if len(matches) == 1:
            jump(os.path.join(REPOS, matches[0]))
            return
    jump(open_branch(repo_dir, name))


def main():
    argv = sys.argv[1:]
    if argv and argv[0] in ('-h', '--help'):
        print(__doc__.strip())
        return
    if argv and argv[0] == '__complete':
        complete(argv[1:])
        return
    if argv and argv[0] in COMMANDS:
        COMMANDS[argv[0]](argv[1:])
        return
    if len(argv) > 2 or any(word.startswith('-') for word in argv):
        raise GelError('unknown arguments, see gel --help')

    repo_dir = current_repo()
    if not argv:
        if repo_dir:
            list_repo(repo_dir)
        else:
            list_everything()
    elif len(argv) == 1 and repo_dir:
        open_here(repo_dir, argv[0])
    else:
        cmd_cd(argv)


if __name__ == '__main__':
    try:
        main()
    except GelError as error:
        print(f'gel: {error}', file=sys.stderr)
        sys.exit(1)
