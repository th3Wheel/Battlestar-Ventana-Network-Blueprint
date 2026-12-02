// ESLint flat config, TypeScript-first, with type-aware rules.
// Prettier owns formatting; eslint-config-prettier (last) turns off the
// ESLint rules that would fight it. No other plugins.
import js from '@eslint/js';
import { defineConfig } from 'eslint/config';
import eslintConfigPrettier from 'eslint-config-prettier/flat';
import globals from 'globals';
import tseslint from 'typescript-eslint';

export default defineConfig(
  { ignores: ['dist/', 'coverage/'] },

  // Every JS and TS file.
  js.configs.recommended,

  // Plain JavaScript (scripts, config files): Node globals, no type info.
  {
    files: ['**/*.{js,mjs,cjs}'],
    languageOptions: { globals: globals.node },
  },

  // TypeScript: strict, type-aware rules.
  {
    files: ['**/*.{ts,mts,cts,tsx}'],
    extends: [tseslint.configs.strictTypeChecked, tseslint.configs.stylisticTypeChecked],
    languageOptions: {
      parserOptions: {
        projectService: true,
        tsconfigRootDir: import.meta.dirname,
      },
    },
  },

  // Last: switch off rules that conflict with Prettier.
  eslintConfigPrettier
);
