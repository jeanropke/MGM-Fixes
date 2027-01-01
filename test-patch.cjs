// Run only against the freshly compiled installer and temporary fixtures.
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const [, , game, build] = process.argv
const installer = path.join(build, 'MGM-Fixes-Patcher.exe')
const exe = 'MINIGOLF.EXE'
const scripts = 'scripts.rbx'
const config = 'MINIGOLF.CFG'
const legacyConfig = 'MGM-WIDE.CFG'
const fixesConfig = 'MGM-FIXES.CFG'
const outputs = ['MGM-Fixes.exe', 'MGM-Fixes.rbx']
const originals = {
  [exe]: fs.readFileSync(path.join(game, exe)),
  [scripts]: fs.readFileSync(path.join(game, scripts)),
  [config]: Buffer.from('Test settings')
}

function check(files, shouldInstall) {
  const folder = fs.mkdtempSync(path.join(build, 'Test game '))
  try {
    for (const [name, data] of Object.entries(files)) {
      fs.writeFileSync(path.join(folder, name), data, { flag: 'wx' })
    }
    const result = spawnSync(installer, [folder], { encoding: 'utf8', timeout: 30000 })
    if (result.error) throw result.error
    assert.equal(result.status, shouldInstall ? 0 : 1, result.stdout + result.stderr)
    const expected = { ...files }
    if (shouldInstall) {
      expected[fixesConfig] ??= files[legacyConfig] ?? files[config]
      for (const name of outputs) expected[name] = fs.readFileSync(path.join(build, name))
    }
    assert.deepEqual(fs.readdirSync(folder).sort(), Object.keys(expected).sort())
    for (const [name, data] of Object.entries(expected)) {
      assert.ok(fs.readFileSync(path.join(folder, name)).equals(data), 'Unexpected changes to ' + name)
    }
    return expected
  } finally {
    for (const name of fs.readdirSync(folder)) fs.unlinkSync(path.join(folder, name))
    fs.rmdirSync(folder)
  }
}

// Verify the filenames used by the game, including its virtual save path.
const binary = fs.readFileSync(path.join(build, outputs[0]))
function readName(offset) {
  return binary.toString('ascii', offset, binary.indexOf(0, offset))
}
assert.equal(readName(binary.readUInt32LE(0x23c0) - 0x400000), outputs[1])
assert.equal(readName(0xf25ec), fixesConfig)
assert.equal(readName(0xf32d8), '/mnt/memcard/' + fixesConfig.toLowerCase())
check(originals, true)
const installed = check({ ...originals, [legacyConfig]: Buffer.from('Previous progress') }, true)
check({ ...installed, [fixesConfig]: Buffer.from('New progress') }, true)
check({ [exe]: originals[exe], [scripts]: originals[scripts] }, false)
for (const name of [exe, scripts, ...outputs]) {
  check({ ...originals, [name]: Buffer.from('Different version') }, false)
}
console.log('Passed filename, installation, save migration, reinstall and conflict tests.')
