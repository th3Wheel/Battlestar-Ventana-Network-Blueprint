// Refuses to run OpenTofu when its private values file, state file or saved plan would sit
// inside this public repository. Real host names, addresses and node names live only in those
// files, so each must resolve, symlinks followed, to a place outside the working tree.
//
//   node scripts/check-opentofu-paths.ts --var-file <path> --state <path> [--plan <path>] [--repo <dir>]
//
// Every path must be absolute, because OpenTofu runs with -chdir and would resolve a relative
// path, or an unexpanded ~, against the module folder instead. --var-file must exist and be a
// regular file that only its owner can read or write (not checked on Windows). --state and
// --plan may not exist yet; their nearest existing parent folder is resolved instead, and when
// they do exist they must be regular files too. A symlink that points nowhere is refused,
// since OpenTofu would write through it, and so is an existing file with other hard links,
// since one of them could be a file inside the repository.
//
// Exit 0 every path passes, 1 a path is inside the repository, two roles are the same file,
// a file has other hard links, or the values file is missing or open to other users, 2 bad
// arguments or the repository root could not be found: fail closed.
import { existsSync, lstatSync, realpathSync, statSync } from 'node:fs';
import { basename, dirname, isAbsolute, join, relative, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

export type PathRole = 'var-file' | 'state' | 'plan';

export interface PathProblem {
  role: PathRole;
  path: string;
  message: string;
}

function lexists(path: string): boolean {
  try {
    lstatSync(path);
    return true;
  } catch {
    return false;
  }
}

// Resolves symlinks in the longest existing prefix of an absolute path, then appends the rest,
// so a path whose file does not exist yet still resolves through a linked parent folder.
// Returns undefined when that prefix is a symlink whose target does not exist.
export function resolveThroughLinks(absolute: string): string | undefined {
  const missing: string[] = [];
  let current = absolute;
  while (!lexists(current)) {
    const parent = dirname(current);
    if (parent === current) return absolute;
    missing.unshift(basename(current));
    current = parent;
  }
  if (!existsSync(current)) return undefined;
  return join(realpathSync(current), ...missing);
}

export function isInside(child: string, parent: string): boolean {
  const rel = relative(parent, child);
  return rel === '' || (rel !== '..' && !rel.startsWith(`..${sep}`) && !isAbsolute(rel));
}

// Problems with one role's path on its own: empty, relative, a dangling link, inside the
// repository, or an existing path of the wrong kind.
function checkOne(role: PathRole, given: string, root: string): PathProblem | undefined {
  if (given.trim() === '') return { role, path: given, message: `--${role} is empty.` };
  if (!isAbsolute(given)) {
    return {
      role,
      path: given,
      message: `--${role} must be an absolute path. OpenTofu runs inside the module folder, so a relative path or a literal ~ would land somewhere else.`,
    };
  }
  const resolved = resolveThroughLinks(given);
  if (resolved === undefined) {
    return { role, path: given, message: 'The path goes through a symlink whose target does not exist.' };
  }
  if (isInside(resolved, root)) {
    return {
      role,
      path: resolved,
      message: `The ${role} path resolves inside the repository (${root}); move it outside the working tree.`,
    };
  }
  return role === 'var-file' ? checkValuesFile(resolved) : checkStateOrPlan(role, resolved);
}

function checkValuesFile(resolved: string): PathProblem | undefined {
  const role = 'var-file';
  if (!existsSync(resolved)) {
    return {
      role,
      path: resolved,
      message: 'The private values file does not exist. Copy the example from examples/ and fill in real values.',
    };
  }
  const stats = statSync(resolved);
  if (!stats.isFile()) return { role, path: resolved, message: 'The private values file is not a regular file.' };
  if (stats.nlink > 1) return hardLinkProblem(role, resolved);
  if (process.platform !== 'win32' && (stats.mode & 0o077) !== 0) {
    return {
      role,
      path: resolved,
      message: `The private values file is open to other users. Run: chmod 600 "${resolved}"`,
    };
  }
  return undefined;
}

function checkStateOrPlan(role: PathRole, resolved: string): PathProblem | undefined {
  if (!existsSync(resolved)) return undefined;
  const stats = statSync(resolved);
  if (!stats.isFile()) {
    return {
      role,
      path: resolved,
      message: `The ${role} path already exists and is not a regular file, such as a folder or /dev/null, so OpenTofu could not keep it.`,
    };
  }
  if (stats.nlink > 1) return hardLinkProblem(role, resolved);
  return undefined;
}

// A file with more than one hard link may also be a file inside the repository, which
// resolving symlinks cannot reveal, so it is refused.
function hardLinkProblem(role: PathRole, resolved: string): PathProblem {
  const name = role === 'var-file' ? 'private values file' : `${role} file`;
  return {
    role,
    path: resolved,
    message: `The ${name} has other hard links, so it could also be a file inside the repository. Find them with: find / -xdev -samefile "${resolved}"`,
  };
}

export function checkPaths(paths: Partial<Record<PathRole, string>>, repoRoot: string): PathProblem[] {
  const root = realpathSync(repoRoot);
  const problems: PathProblem[] = [];
  for (const role of ['var-file', 'state', 'plan'] as const) {
    const given = paths[role];
    if (given === undefined) continue;
    const problem = checkOne(role, given, root);
    if (problem) problems.push(problem);
  }
  if (problems.length === 0) problems.push(...collisions(paths));
  return problems;
}

// Two roles that resolve to the same file would let a saved plan overwrite the state or the
// values file, so each role must point somewhere of its own. Files that already exist are
// compared by device and inode, which catches the same file reached through a bind mount or
// through a path that differs only in case on a case-insensitive file system. Paths that do
// not exist yet are compared ignoring case on every platform, since macOS and Windows would
// make them one file.
function fileIdentity(resolved: string): string {
  if (!existsSync(resolved)) return `path:${resolved.toLowerCase()}`;
  const stats = statSync(resolved, { bigint: true });
  return `inode:${stats.dev}:${stats.ino}`;
}

function collisions(paths: Partial<Record<PathRole, string>>): PathProblem[] {
  const seen = new Map<string, PathRole>();
  const problems: PathProblem[] = [];
  for (const role of ['var-file', 'state', 'plan'] as const) {
    const given = paths[role];
    if (given === undefined) continue;
    const resolved = resolveThroughLinks(given) ?? given;
    const identity = fileIdentity(resolved);
    const other = seen.get(identity);
    if (other !== undefined) {
      problems.push({
        role,
        path: resolved,
        message: `The ${role} path is the same file as the ${other} path, or differs from it only in letter case, which macOS and Windows treat as one file.`,
      });
    } else {
      seen.set(identity, role);
    }
  }
  return problems;
}

// The repository root is the nearest folder above this script that holds .git, which is a
// folder in a clone and a file in a git worktree. Looking for it directly avoids running git
// from whatever PATH the task was started with.
function repoRootFromScript(): string | undefined {
  let dir = dirname(fileURLToPath(import.meta.url));
  for (;;) {
    if (existsSync(join(dir, '.git'))) return dir;
    const parent = dirname(dir);
    if (parent === dir) return undefined;
    dir = parent;
  }
}

export function parseArgs(argv: string[]): { paths: Partial<Record<PathRole, string>>; repo?: string } | undefined {
  const paths: Partial<Record<PathRole, string>> = {};
  let repo: string | undefined;
  for (let i = 0; i < argv.length; i += 2) {
    const flag = argv[i];
    const value = argv[i + 1];
    if (value === undefined) return undefined;
    if (flag === '--repo') repo = value;
    else if (flag === '--var-file' || flag === '--state' || flag === '--plan') {
      paths[flag.slice(2) as PathRole] = value;
    } else return undefined;
  }
  if (paths['var-file'] === undefined || paths.state === undefined) return undefined;
  return { paths, repo };
}

function main(argv: string[]): number {
  const parsed = parseArgs(argv);
  if (!parsed) {
    console.error('usage: check-opentofu-paths.ts --var-file <path> --state <path> [--plan <path>] [--repo <dir>]');
    return 2;
  }
  const repo = parsed.repo ?? repoRootFromScript();
  if (!repo || !existsSync(repo)) {
    console.error('Could not find the repository root.');
    return 2;
  }
  const problems = checkPaths(parsed.paths, repo);
  for (const problem of problems) console.error(`${problem.role}: ${problem.path}: ${problem.message}`);
  return problems.length === 0 ? 0 : 1;
}

if (process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))) {
  process.exitCode = main(process.argv.slice(2));
}
