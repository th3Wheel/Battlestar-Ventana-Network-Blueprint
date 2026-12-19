import { spawnSync } from 'node:child_process';
import { chmodSync, linkSync, mkdirSync, mkdtempSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { checkPaths, isInside, parseArgs, resolveThroughLinks } from '../scripts/check-opentofu-paths.ts';

const SCRIPT = fileURLToPath(new URL('../scripts/check-opentofu-paths.ts', import.meta.url));

function sandbox() {
  const base = mkdtempSync(join(tmpdir(), 'tofu-paths-'));
  const repo = join(base, 'repo');
  const home = join(base, 'home');
  mkdirSync(join(repo, 'infrastructure'), { recursive: true });
  mkdirSync(join(home, '.config', 'battlestar-ventana'), { recursive: true });
  const varFile = join(home, '.config', 'battlestar-ventana', 'proxmox.local.tfvars');
  writeFileSync(varFile, 'nodes = []\n');
  chmodSync(varFile, 0o600);
  return { base, repo, home, varFile };
}

describe('isInside', () => {
  it('treats the folder itself and its children as inside, siblings as outside', () => {
    expect(isInside('/r', '/r')).toBe(true);
    expect(isInside('/r/a/b', '/r')).toBe(true);
    expect(isInside('/r2/a', '/r')).toBe(false);
    expect(isInside('/a', '/r')).toBe(false);
  });

  it('treats a child folder whose name starts with two dots as inside', () => {
    expect(isInside('/r/..state/terraform.tfstate', '/r')).toBe(true);
  });
});

describe('checkPaths', () => {
  it('accepts a values file, state and plan that all live outside the repository', () => {
    const { repo, home, varFile } = sandbox();
    expect(
      checkPaths(
        {
          'var-file': varFile,
          state: join(home, '.local/state/bv/proxmox.tfstate'),
          plan: join(home, '.local/state/bv/proxmox.tfplan'),
        },
        repo
      )
    ).toEqual([]);
  });

  it('refuses a values file inside the repository', () => {
    const { repo, home } = sandbox();
    const inside = join(repo, 'infrastructure', 'proxmox.tfvars');
    writeFileSync(inside, '');
    const problems = checkPaths({ 'var-file': inside, state: join(home, 's.tfstate') }, repo);
    expect(problems.map((p) => p.role)).toEqual(['var-file']);
  });

  it('refuses a state file that does not exist yet but would be created in the repository', () => {
    const { repo, varFile } = sandbox();
    const problems = checkPaths({ 'var-file': varFile, state: join(repo, 'new', 'deeper', 'terraform.tfstate') }, repo);
    expect(problems.map((p) => p.role)).toEqual(['state']);
  });

  it('refuses a path outside the repository that is a symlink into it', () => {
    const { base, repo, varFile } = sandbox();
    const link = join(base, 'linked-state');
    symlinkSync(join(repo, 'infrastructure'), link, 'dir');
    const problems = checkPaths({ 'var-file': varFile, state: join(link, 'terraform.tfstate') }, repo);
    expect(problems.map((p) => p.role)).toEqual(['state']);
  });

  it('refuses a values file linked from outside the repository to a file inside it', () => {
    const { base, repo, home } = sandbox();
    const target = join(repo, 'real.tfvars');
    writeFileSync(target, '');
    const link = join(base, 'outside.tfvars');
    symlinkSync(target, link);
    const problems = checkPaths({ 'var-file': link, state: join(home, 's.tfstate') }, repo);
    expect(problems.map((p) => p.role)).toEqual(['var-file']);
  });

  it('refuses a plan inside the repository', () => {
    const { repo, home, varFile } = sandbox();
    const problems = checkPaths(
      { 'var-file': varFile, state: join(home, 's.tfstate'), plan: join(repo, 'proxmox.tfplan') },
      repo
    );
    expect(problems.map((p) => p.role)).toEqual(['plan']);
  });

  it('explains a missing values file', () => {
    const { repo, home } = sandbox();
    const problems = checkPaths({ 'var-file': join(home, 'nope.tfvars'), state: join(home, 's.tfstate') }, repo);
    expect(problems).toHaveLength(1);
    expect(problems[0]?.message).toMatch(/does not exist/);
  });

  it('refuses a values path that is a folder', () => {
    const { repo, home } = sandbox();
    const problems = checkPaths({ 'var-file': join(home, '.config'), state: join(home, 's.tfstate') }, repo);
    expect(problems[0]?.message).toMatch(/not a regular file/);
  });

  it.each([
    ['a relative path, which OpenTofu would resolve against the module folder', '../../st/x.tfstate', 'absolute'],
    ['a literal ~, which OpenTofu does not expand', '~/.local/state/x.tfstate', 'absolute'],
    ['an empty path', '  ', 'empty'],
  ])('refuses %s', (_case, state, message) => {
    const { repo, varFile } = sandbox();
    const problems = checkPaths({ 'var-file': varFile, state }, repo);
    expect(problems.map((p) => p.role)).toEqual(['state']);
    expect(problems[0]?.message).toContain(message);
  });

  it('refuses a state path that is a broken symlink into the repository', () => {
    const { base, repo, varFile } = sandbox();
    const link = join(base, 'dangling.tfstate');
    symlinkSync(join(repo, 'not-there-yet.tfstate'), link);
    const problems = checkPaths({ 'var-file': varFile, state: link }, repo);
    expect(problems.map((p) => p.role)).toEqual(['state']);
    expect(problems[0]?.message).toContain('symlink');
  });

  it('refuses a state path that exists but is not a regular file, such as /dev/null', () => {
    const { repo, varFile } = sandbox();
    const problems = checkPaths({ 'var-file': varFile, state: '/dev/null' }, repo);
    expect(problems.map((p) => p.role)).toEqual(['state']);
  });

  it('refuses a plan path that is an existing folder', () => {
    const { repo, home, varFile } = sandbox();
    const problems = checkPaths({ 'var-file': varFile, state: join(home, 's.tfstate'), plan: home }, repo);
    expect(problems.map((p) => p.role)).toEqual(['plan']);
  });

  it('refuses a plan path that is the state file, so a plan cannot overwrite state', () => {
    const { repo, home, varFile } = sandbox();
    const state = join(home, 's.tfstate');
    const problems = checkPaths({ 'var-file': varFile, state, plan: state }, repo);
    expect(problems.map((p) => p.role)).toEqual(['plan']);
  });

  it('refuses a plan path that links to the values file', () => {
    const { base, repo, varFile } = sandbox();
    const link = join(base, 'plan-link');
    symlinkSync(varFile, link);
    const problems = checkPaths({ 'var-file': varFile, state: join(base, 's.tfstate'), plan: link }, repo);
    expect(problems.map((p) => p.role)).toEqual(['plan']);
  });

  it.skipIf(process.platform === 'win32')('refuses a values file that other users can read', () => {
    const { repo, home, varFile } = sandbox();
    chmodSync(varFile, 0o644);
    const problems = checkPaths({ 'var-file': varFile, state: join(home, 's.tfstate') }, repo);
    expect(problems.map((p) => p.role)).toEqual(['var-file']);
    expect(problems[0]?.message).toContain('chmod 600');
  });

  it('refuses state and plan paths that do not exist yet and differ only in case', () => {
    const { repo, home, varFile } = sandbox();
    const problems = checkPaths(
      { 'var-file': varFile, state: join(home, 'Proxmox.tfstate'), plan: join(home, 'proxmox.tfstate') },
      repo
    );
    expect(problems.map((p) => p.role)).toEqual(['plan']);
    expect(problems[0]?.message).toContain('letter case');
  });

  it('refuses state and plan paths in folders that do not exist yet and differ only in case', () => {
    const { repo, home, varFile } = sandbox();
    const problems = checkPaths(
      { 'var-file': varFile, state: join(home, 'State', 'x.tfstate'), plan: join(home, 'state', 'x.tfstate') },
      repo
    );
    expect(problems.map((p) => p.role)).toEqual(['plan']);
  });

  it('refuses state and plan paths that are hard links to each other', () => {
    const { repo, home, varFile } = sandbox();
    const state = join(home, 's.tfstate');
    const plan = join(home, 'p.tfplan');
    writeFileSync(state, '{}');
    linkSync(state, plan);
    const problems = checkPaths({ 'var-file': varFile, state, plan }, repo);
    expect(problems.map((p) => p.role)).toEqual(['state', 'plan']);
    expect(problems.every((p) => p.message.includes('hard links'))).toBe(true);
  });

  it('refuses a state file outside the repository that is a hard link to a file inside it', () => {
    const { repo, home, varFile } = sandbox();
    const tracked = join(repo, 'infrastructure', 'tracked.txt');
    const state = join(home, 's.tfstate');
    writeFileSync(tracked, 'tracked');
    linkSync(tracked, state);
    const problems = checkPaths({ 'var-file': varFile, state }, repo);
    expect(problems.map((p) => p.role)).toEqual(['state']);
    expect(problems[0]?.message).toContain('hard links');
  });

  it('refuses a values file that has another hard link', () => {
    const { repo, home, varFile } = sandbox();
    linkSync(varFile, join(home, 'copy.tfvars'));
    const problems = checkPaths({ 'var-file': varFile, state: join(home, 's.tfstate') }, repo);
    expect(problems.map((p) => p.role)).toEqual(['var-file']);
    expect(problems[0]?.message).toContain('private values file has other hard links');
  });
});

describe('resolveThroughLinks', () => {
  it('returns the path unchanged in form when nothing on it exists', () => {
    const { base } = sandbox();
    expect(resolveThroughLinks(join(base, 'a', 'b', 'c'))).toMatch(/a[\\/]b[\\/]c$/);
  });
});

describe('parseArgs', () => {
  it('needs both --var-file and --state', () => {
    expect(parseArgs(['--var-file', 'a'])).toBeUndefined();
    expect(parseArgs(['--state', 'b'])).toBeUndefined();
    expect(parseArgs(['--var-file', 'a', '--state', 'b'])).toEqual({ paths: { 'var-file': 'a', state: 'b' } });
  });

  it('rejects unknown flags and a flag without a value', () => {
    expect(parseArgs(['--var-file', 'a', '--state', 'b', '--force', 'x'])).toBeUndefined();
    expect(parseArgs(['--var-file', 'a', '--state'])).toBeUndefined();
  });
});

describe('the command line', () => {
  const run = (...args: string[]) => spawnSync(process.execPath, [SCRIPT, ...args], { encoding: 'utf8' });

  it('exits 0 when every path is outside the repository', () => {
    const { repo, home, varFile } = sandbox();
    expect(run('--repo', repo, '--var-file', varFile, '--state', join(home, 's.tfstate')).status).toBe(0);
  });

  it('exits 1 and names the path when one is inside the repository', () => {
    const { repo, varFile } = sandbox();
    const result = run('--repo', repo, '--var-file', varFile, '--state', join(repo, 'terraform.tfstate'));
    expect(result.status).toBe(1);
    expect(result.stderr).toContain('state:');
  });

  it('finds the repository from its own location when --repo is left out', () => {
    const { home, varFile } = sandbox();
    const repoRoot = fileURLToPath(new URL('..', import.meta.url));
    expect(run('--var-file', varFile, '--state', join(home, 's.tfstate')).status).toBe(0);
    const result = run('--var-file', varFile, '--state', join(repoRoot, 'not-a-real.tfstate'));
    expect(result.status).toBe(1);
    expect(result.stderr).toContain('inside the repository');
  });

  it('exits 2 on bad arguments, so a misconfigured task cannot pass silently', () => {
    expect(run().status).toBe(2);
    expect(run('--var-file', 'a').status).toBe(2);
  });
});
