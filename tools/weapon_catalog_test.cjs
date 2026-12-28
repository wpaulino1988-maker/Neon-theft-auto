// Run with node tools/weapon_catalog_test.cjs on a checkout with installed art.
const fs = require('node:fs')
const path = require('node:path')
const assert = require('node:assert/strict')
const root = path.resolve(__dirname, '..')
const catalog = require('../assets/weapons/weapon_catalog.json')
const lines = fs.readFileSync(path.join(root, 'assets/weapons/INDEX.tsv'), 'utf8').trim().split(/\r?\n/)
const expected = new Map()
for (const line of lines.slice(1)) {
  const [id, group, folder, , , glb] = line.split('\t')
  assert(!expected.has(id), `Duplicate index ID: ${id}`)
  expected.set(id, { group, folder, glb })
}

const counts = { gun: 0, extra: 0 }
const seen = new Set()
for (const { id, group, subfolder, glb, file_size_bytes } of catalog.items) {
  assert(!seen.has(id), `Duplicate catalog ID: ${id}`)
  seen.add(id)
  assert.deepEqual({ group, folder: subfolder, glb }, expected.get(id), id)
  assert.match(glb, /^res:\/\/assets\/weapons\/.+\.glb$/)
  const file = fs.statSync(path.join(root, glb.slice(6)))
  assert(file.isFile() && file.size > 0, glb)
  assert.equal(file_size_bytes, file.size, `Stale byte count: ${id}`)
  counts[group]++
}
assert.deepEqual(seen, new Set(expected.keys()))
assert.equal(catalog.gun_count, counts.gun)
assert.equal(catalog.extra_count, counts.extra)
assert.equal(catalog.total_glbs, seen.size)
console.log(`PASS: ${counts.gun} guns, ${counts.extra} extras, ${seen.size} indexed models verified`)
