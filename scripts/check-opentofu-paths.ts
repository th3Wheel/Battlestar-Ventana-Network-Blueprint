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
// since OpenTofu would write through it.
//
// Exit 0 every path passes, 1 a path is inside the repository, two roles are the same file,
// or the values file is missing or open to other users, 2 bad arguments or the repository
// root could not be found: fail closed.
import { spawnSync } from 'node:child_process';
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

export function checkPaths(paths: Partial<Record<PathRole, string>>, repoRoot: string): PathProblem[] {
  const root = realpathSync(repoRoot);
  const problems: PathProblem[] = [];
  for (const role of ['var-file', 'state', 'plan'] as const) {
    const given = paths[role];
    if (given === undefined) continue;
    if (given.trim() === '') {
      problems.push({ role, path: given, message: `--${role} is empty.` });
      continue;
    }
    if (!isAbsolute(given)) {
      problems.push({
        role,
        path: given,
        message: `--${role} must be an absolute path. OpenTofu runs inside the module folder, so a relative path or a literal ~ would land somewhere else.`,
      });
      continue;
    }
    const resolved = resolveThroughLinks(given);
    if (resolved === undefined) {
      problems.push({ role, path: given, message: 'The path goes through a symlink whose target does not exist.' });
      continue;
    }
    if (isInside(resolved, root)) {
      problems.push({
        role,
        path: resolved,
        message: `The ${role} path resolves inside the repository (${root}); move it outside the working tree.`,
      });
      continue;
    }
    if (role === 'var-file') {
      if (!existsSync(resolved)) {
        problems.push({
          role,
          path: resolved,
          message: 'The private values file does not exist. Copy the example from examples/ and fill in real values.',
        });
      } else if (!statSync(resolved).isFile()) {
        problems.push({ role, path: resolved, message: 'The private values file is not a regular file.' });
      } else if (process.platform !== 'win32' && (statSync(resolved).mode & 0o077) !== 0) {
        problems.push({
          role,
          path: resolved,
          message: `The private values file is open to other users. Run: chmod 600 "${resolved}"`,
        });
      }
    } else if (existsSync(resolved) && !statSync(resolved).isFile()) {
      problems.push({
        role,
        path: resolved,
        message: `The ${role} path already exists and is not a regular file, such as a folder or /dev/null, so OpenTofu could not keep it.`,
      });
    }
  }
  if (problems.length === 0) problems.push(...collisions(paths));
  return problems;
}

// Two roles that resolve to the same file would let a saved plan overwrite the state or the
// values file, so each role must point somewhere of its own. Files that already exist are
// compared by device and inode as well, so two hard links to one file count as the same file.
function fileIdentity(resolved: string): string {
  if (!existsSync(resolved)) return `path:${resolved}`;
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
      problems.push({ role, path: resolved, message: `The ${role} path is the same file as the ${other} path.` });
    } else {
      seen.set(identity, role);
    }
  }
  return problems;
}

function repoRootFromGit(): string | undefined {
  const here = dirname(fileURLToPath(import.meta.url));
  const result = spawnSync('git', ['rev-parse', '--show-toplevel'], { cwd: here, encoding: 'utf8' });
  return result.status === 0 ? result.stdout.trim() : undefined;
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
  const repo = parsed.repo ?? repoRootFromGit();
  if (!repo || !existsSync(repo)) {
    console.error('Could not find the repository root.');
    return 2;
  }
  const problems = checkPaths(parsed.paths, repo);
  for (const problem of problems) console.error(`${problem.role}: ${problem.path}: ${problem.message}`);
  return problems.length === 0 ? 0 : 1;
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
