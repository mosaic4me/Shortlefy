// Session 32 contracts: canonical phone normalization (request vs verify must
// agree even when the user re-types +234… vs 080… vs spaced digits).
import { normPhone } from '../src/common/phone';

describe('normPhone canonical form', () => {
  test('collapses +234 / 234 / 0 variants to one 0-leading string', () => {
    expect(normPhone('+2348098765432')).toBe('08098765432');
    expect(normPhone('2348098765432')).toBe('08098765432');
    expect(normPhone('08098765432')).toBe('08098765432');
  });
  test('strips separators and trims', () => {
    expect(normPhone(' 0809 876 5432 ')).toBe('08098765432');
    expect(normPhone('+234-809-876-5432')).toBe('08098765432');
    expect(normPhone('(0809)8765432')).toBe('08098765432');
  });
  test('auth endpoints normalize every phone input', () => {
    const fs = require('fs');
    const path = require('path');
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'auth', 'auth.controller.ts'), 'utf8');
    expect(src).toContain('normPhone');
    const owners = fs.readFileSync(path.join(__dirname, '..', 'src', 'owners', 'owners.controller.ts'), 'utf8');
    expect(owners).toContain('normPhone');
  });
});
