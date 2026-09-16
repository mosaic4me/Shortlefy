// Minimal ICS import parser (v2 calendar sync, §18): extracts DATE or DATE-TIME
// VEVENT ranges from feeds owners maintain elsewhere (Airbnb/Vrbo export URLs).
// Returns {start, end} ISO-date pairs; invalid events are skipped, never thrown.
export interface IcsRange { start: string; end: string }

export function parseIcs(ics: string): IcsRange[] {
  const out: IcsRange[] = [];
  const chunks = ics.split(/BEGIN:VEVENT/i).slice(1);
  for (const c of chunks) {
    const body = c.split(/END:VEVENT/i)[0] ?? '';
    const get = (k: string): string | null => {
      // Unfold continuations then match "KEY[;params]:value".
      const unfolded = body.replace(/\r?\n[ \t]/g, '');
      const m = unfolded.match(new RegExp(`^${k}(;[^:\\r\\n]*)?:([^\\r\\n]+)`, 'mi'));
      return m ? m[2].trim() : null;
    };
    const norm = (v: string | null): string | null => {
      if (!v) return null;
      const d8 = v.match(/^(\d{4})(\d{2})(\d{2})/);
      if (d8) return `${d8[1]}-${d8[2]}-${d8[3]}`;
      const iso = v.match(/^(\d{4}-\d{2}-\d{2})/);
      return iso ? iso[1] : null;
    };
    const start = norm(get('DTSTART'));
    const end = norm(get('DTEND'));
    if (start && end && end >= start) out.push({ start, end });
  }
  return out;
}
