// Refuses to run OpenTofu when its private values file, state file or saved plan would sit
// inside this public repository. Real host names, addresses and node names live only in those
// files, so each must resolve, symlinks followed, to a place outside the working tree.
//
//   node scripts/check-opentofu-paths.ts --var-file <path> --state <path> [--plan <path>] [--repo <dir>]
//
// --var-file must exist and be a regular file. --state and --plan may not exist yet; their
// nearest existing parent folder is resolved instead. A leading ~/ means the home folder.
//
// Exit 0 every path is outside the repository, 1 a path is inside it or the values file is
// missing, 2 bad arguments or the repository root could not be found: fail closed.
import { spawnSync } from 'node:child_process';
import { existsSync, realpathSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { basename, dirname, isAbsolute, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export type PathRole = 'var-file' | 'state' | 'plan';

export interface PathProblem {
  role: PathRole;
  path: string;
  message: string;
}

export function expandHome(path: string, home = homedir()): string {
  if (path === '~') return home;
  if (path.startsWith('~/') || path.startsWith('~\\')) return join(home, path.slice(2));
  return path;
}

// Resolves symlinks in the longest existing prefix of the path, then appends the rest, so a
// path whose file does not exist yet still resolves through a linked parent folder.
export function resolveThroughLinks(path: string): string {
  const absolute = resolve(path);
  const missing: string[] = [];
  let current = absolute;
  while (!existsSync(current)) {
    const parent = dirname(current);
    if (parent === current) return absolute;
    missing.unshift(basename(current));
    current = parent;
  }
  return join(realpathSync(current), ...missing);
}

export function isInside(child: string, parent: string): boolean {
  const rel = relative(parent, child);
  return rel === '' || (!rel.startsWith('..') && !isAbsolute(rel));
}

export function checkPaths(
  paths: Partial<Record<PathRole, string>>,
  repoRoot: string,
  home = homedir()
): PathProblem[] {
  const root = realpathSync(repoRoot);
  const problems: PathProblem[] = [];
  for (const role of ['var-file', 'state', 'plan'] as const) {
    const given = paths[role];
    if (given === undefined) continue;
    if (given.trim() === '') {
      problems.push({ role, path: given, message: `--${role} is empty.` });
      continue;
    }
    const resolved = resolveThroughLinks(expandHome(given, home));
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
      }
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
