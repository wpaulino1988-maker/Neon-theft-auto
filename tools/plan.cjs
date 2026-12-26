// Run with Node 18+ from any directory. Read-only, no packages or hooks.
const fs = require('node:fs')
const path = require('node:path')
const {execFileSync} = require('node:child_process')
const cwd = path.resolve(__dirname, '..')
const git = (...args) => execFileSync('git', args, {cwd, encoding:'utf8'}).trimEnd()
const file = 'MASTER_PLAN.md'
const read = name => fs.readFileSync(path.join(cwd, name), 'utf8')
const idPattern = /^[A-Z]+-\d{3,}$/
const items = raw => raw === '-' ? [] : raw.split(',').map(s => s.trim())
const active = state => ['doing','review'].includes(state)
const matches = (p, f) => p.endsWith('/') ? f.startsWith(p) : p === f

function inspect(text, before = '', selection = [], files = []) {
  const errors = [], warnings = [], tasks = new Map(), owners = new Map()
  function parse(source) {
    const lines = source.split(/\r?\n/)
    const start = lines.indexOf('| ID | State | Owner | Base | Needs | Scope | Work and next step | Evidence |')
    if (start < 0) {errors.push('Missing task table'); return []}
    const rows = []
    for (const line of lines.slice(start + 2)) {
      if (!line.startsWith('|')) break
      const fields = line.split('|').slice(1,-1).map(x => x.trim())
      if (!line.endsWith('|') || fields.length !== 8 || fields.some(x=>!x)) {
        errors.push('Malformed task: ' + line); continue
      }
      const [id,state,owner,base,needs,scope,work,proof] = fields
      rows.push({id,state,owner,base,needs:items(needs),scope:items(scope),work,proof})
    }
    if (!rows.length) errors.push('Empty task table')
    return rows
  }
  for (const row of parse(text)) {
    const {id,state,owner,base,scope,proof,work} = row
    if (!idPattern.test(id) || tasks.has(id)) errors.push(id+' invalid or duplicate ID')
    tasks.set(id,row)
    if (!['ready','doing','review','playtest','hold','done'].includes(state)) errors.push(id+' invalid state')
    if (!scope.length || scope.some(p=>!p || p.startsWith('/') || p.includes('..') || /[\\*:]/.test(p))) errors.push(id+' invalid scope')
    if (work === '-') errors.push(id+' missing action')
    if (['done','review','playtest'].includes(state) && (proof.length < 8 || /^(pending|none|todo|tbd)/i.test(proof))) errors.push(id+' missing evidence')
    if (active(state)) {
      if (!/^[\w.-]+$/.test(owner) || owner === '-' || !/^[0-9a-f]{7,40}$/.test(base)) errors.push(id+' needs one owner and base commit')
      for (const prev of owners.values()) {
        if (prev.owner === owner) errors.push(id+' owner already assigned to '+prev.id)
        if (prev.scope.some(a=>scope.some(b=>matches(a,b)||matches(b,a)))) errors.push(id+' overlaps '+prev.id)
      }
      owners.set(id,row)
    }
  }
  const seen = new Set()
  function visit(id, chain = []) {
    if (chain.includes(id)) {errors.push('Dependency cycle '+chain.concat(id).join(' -> '));return}
    if (seen.has(id)) return
    seen.add(id)
    const row = tasks.get(id)
    for (const dep of row.needs) {
      if (!tasks.has(dep)) {errors.push(id+' unknown dependency '+dep); continue}
      if ((active(row.state)||row.state==='done'||selection.includes(id)) && tasks.get(dep).state!=='done') errors.push(id+' needs '+dep)
      visit(dep,chain.concat(id))
    }
  }
  for (const id of tasks.keys()) visit(id)
  if (before) for (const old of parse(before)) {
    const row = tasks.get(old.id)
    if (!row) errors.push(old.id+' missing permanent record')
    else if (old.state==='done' && row.state!=='done' && !/reopen: .{8}/i.test(row.proof)) errors.push(old.id+' missing reopen reason')
    else if (active(old.state) && active(row.state) && old.owner!==row.owner && !/reassign: .{8}/i.test(row.proof)) errors.push(old.id+' missing reassignment note')
  }
  for (const id of selection) {
    const row = tasks.get(id)
    if (!row || !['doing','review','done','playtest'].includes(row.state) || row.owner==='-') errors.push(id+' not assigned')
  }
  for (const f of files) {
    if (!selection.some(id=>tasks.get(id)?.scope.some(p=>matches(p,f))) && f!==file) errors.push('Outside selected scope: '+f)
    if (/^assets\/.*\.(glb|png|jpg|ogg|wav|mp3|blend|webp|exr|res|bin)$/i.test(f) || /(^|\/)(\.env|.*\.(pem|key))$/i.test(f)) errors.push('Private payload: '+f)
  }
  for (const row of owners.values()) if (row.proof!=='-') warnings.push(row.id+' check existing evidence before reruns')
  return {tasks,errors,warnings}
}

if (require.main===module) {
  const args = process.argv.slice(2)
  const staged = args[0]==='--staged'
  if (staged && args.length<2 || !staged && args.length) throw Error('Usage: node tools/plan.cjs [--staged ID ...]')
  const before = git('ls-tree','--name-only','HEAD','--',file) ? git('show','HEAD:'+file) : ''
  const files = staged ? git('diff','--cached','--no-renames','--name-only','-z').split('\0').filter(Boolean) : []
  const result = inspect(staged ? git('show',':'+file) : read(file),before,args.slice(1),files)
  if (staged && !files.length) result.errors.push('No staged files')
  for (const f of ['AGENTS.md','GEMINI.md','CLAUDE.md','README.md']) {
    if (!(staged ? git('show',':'+f) : read(f)).includes('(MASTER_PLAN.md)')) result.errors.push('Missing plan link in '+f)
  }
  for (const row of result.tasks.values()) if (active(row.state) && !git('rev-parse','HEAD').startsWith(row.base)) result.warnings.push(row.id+' compare base '+row.base+' with HEAD')
  if (git('status','--porcelain','--untracked-files=normal')) result.warnings.push('Review local changes before assigning or integrating')
  result.errors.forEach(e=>console.error('BLOCK',e))
  result.warnings.forEach(e=>console.warn('CHECK',e))
  console.log(result.tasks.size+' tasks, '+result.errors.length+' blockers')
  if (result.errors.length) process.exitCode=1
}
module.exports = inspect
