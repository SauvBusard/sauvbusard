export function parseCsv(text: string): string[][] {
  const rows: string[][] = []
  let row: string[] = []
  let cell = ''
  let quoted = false
  const t = text.replace(/^\uFEFF/, '')
  for (let i = 0; i < t.length; i++) {
    const c = t[i]!
    if (quoted) {
      if (c === '"' && t[i + 1] === '"') {
        cell += '"'
        i += 1
      } else if (c === '"') quoted = false
      else cell += c
    } else if (c === '"') quoted = true
    else if (c === ',' || c === ';') {
      row.push(cell)
      cell = ''
    } else if (c === '\n' || c === '\r') {
      if (c === '\r' && t[i + 1] === '\n') i += 1
      row.push(cell)
      rows.push(row)
      row = []
      cell = ''
    } else cell += c
  }
  if (cell || row.length) {
    row.push(cell)
    rows.push(row)
  }
  return rows.filter((r) => r.some((x) => x !== ''))
}

export function leaks(text: string, contacts: (string | null)[]): string[] {
  const problems: string[] = []
  const header = parseCsv(text)[0] ?? []
  for (const h of header) if (/farmer|agriculteur|contact/i.test(h)) problems.push(`colonne ${h}`)
  for (const c of contacts) if (c && text.includes(c)) problems.push(`contact ${c}`)
  return problems
}
