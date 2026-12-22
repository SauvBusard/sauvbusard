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

export interface Hidden {
  id: string
  lat: number
  lon: number
}

export function leaks(text: string, contacts: (string | null)[], hidden: Hidden[]): string[] {
  const problems: string[] = []
  const rows = parseCsv(text)
  const header = rows[0] ?? []
  const idCol = header.findIndex((h) => /^(id|identifiant)$/i.test(h.trim()))
  const coordCols = header.map((h, i) => (/^(lat|lon|lng|latitude|longitude|position|coord)/i.test(h.trim()) ? i : -1)).filter((i) => i >= 0)
  for (const h of header) if (/farmer|agriculteur|contact/i.test(h)) problems.push(`colonne ${h}`)
  for (const c of contacts) if (c && text.includes(c)) problems.push(`contact ${c}`)
  for (const rec of hidden) {
    for (const v of [rec.lat, rec.lon]) if (text.includes(v.toFixed(4))) problems.push(`coordonnée exacte ${v.toFixed(4)} de ${rec.id}`)
  }
  if (idCol >= 0 && coordCols.length) {
    const hiddenIds = new Set(hidden.map((h) => h.id))
    for (const r of rows.slice(1)) if (hiddenIds.has(r[idCol] ?? '')) for (const c of coordCols) if ((r[c] ?? '') !== '') problems.push(`ligne floutée ${r[idCol]} avec ${header[c]}=${r[c]}`)
  }
  return problems
}
