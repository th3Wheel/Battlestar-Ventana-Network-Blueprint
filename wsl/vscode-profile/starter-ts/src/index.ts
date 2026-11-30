export interface Greeting {
  readonly name: string;
  readonly punctuation?: '!' | '.';
}

export function greet({ name, punctuation = '.' }: Greeting): string {
  return `Hello, ${name}${punctuation}`;
}
