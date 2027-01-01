// Encode only the changes. A copy can refer to any part of the original file,
// including resources and script text that moved to a different offset.
const fs = require('node:fs')
const path = require('node:path')
const { createHash } = require('node:crypto')
const [, , gameDir, buildDir, destination] = process.argv
const chunks = [Buffer.from('MGM1')]

function integer(value) {
  const bytes = Buffer.alloc(4)
  bytes.writeInt32LE(value)
  chunks.push(bytes)
}

function digest(bytes) {
  return createHash('sha256').update(bytes).digest()
}

function encode(original, modified) {
  const source = fs.readFileSync(path.join(gameDir, original))
  const target = fs.readFileSync(path.join(buildDir, modified))
  chunks.push(digest(source), digest(target))
  integer(target.length)

  // Positive lengths copy from the source offset that follows.
  // Negative lengths introduce that many bytes of new data.
  let start = 0
  let added = 0
  function flush(end) {
    if (end > start) {
      integer(start - end)
      chunks.push(target.subarray(start, end))
      added += end - start
    }
  }

  const minCopy = 8
  let i = 0
  while (i + minCopy <= target.length) {
    const prefix = target.subarray(i, i + minCopy)
    const offset = prefix.equals(source.subarray(i, i + minCopy)) ? i : source.indexOf(prefix)
    if (offset < 0) {
      i++
      continue
    }
    flush(i)
    let size = minCopy
    while (i + size < target.length && target[i + size] === source[offset + size]) size++
    integer(size)
    integer(offset)
    i += size
    start = i
  }
  flush(target.length)
  console.log(modified + ' needs ' + added + ' new bytes out of ' + target.length)
}

encode('MINIGOLF.EXE', 'MGM-Fixes.exe')
encode('scripts.rbx', 'MGM-Fixes.rbx')
const patch = Buffer.concat(chunks)
// Stop for review if a build starts including large blocks of data.
if (patch.length > 16384) throw Error('Unexpected patch size. Inspect the changes before packaging.')
fs.writeFileSync(destination, patch, { flag: 'wx' })
