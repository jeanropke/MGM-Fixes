// Generate a separate RBX for MGM-Fixes. Keep the original scripts intact.
const fs = require('node:fs')
const assert = require('node:assert/strict')
const [, , source, destination] = process.argv
const pack = fs.readFileSync(source)
const count = pack.readUInt32LE(8)
const magic = 0x0ba99a9e
assert.equal(pack.readUInt32LE(0), magic)
assert.ok(20 + count * 8 < pack.length)

function entry(name) {
  for (let i = 20; i < 20 + count * 8; i += 8) {
    const offset = pack.readUInt32LE(i + 4)
    if (pack.toString('ascii', offset + 8, offset + 9 + name.length) === name + '\0') {
      assert.equal(pack.readUInt32LE(offset), magic)
      return { index: i, offset, size: pack.readUInt32LE(offset + 4) }
    }
  }
  throw Error('Missing RBX entry ' + name)
}

const script = entry('OPTIONS.PY')
const compiled = entry('OPTIONS.PYO')
const start = script.offset + 24
let py = pack.toString('latin1', start, start + script.size).replaceAll('\r\n','\n')
function change(pattern, replacement) {
  const next = py.replace(pattern, () => replacement)
  assert.notEqual(next, py, 'Unexpected OPTIONS.PY layout at ' + pattern)
  py = next
}

// The embedded Python predates list comprehensions and conditional expressions.
change(/^ +\( "Display Mode".*$/m, `                     ("Display Mode", "Borderless hides the frame. Windowed adds a title bar. Save to apply."),
                     ("Resolution", "Auto fills the screen in Borderless mode or fits a smaller window. Save to apply."),
                     ("HUD Scale", "Changes the size of the game indicators. Auto adjusts to your resolution."),`)
change(/^DISPLAY_CHANGE_TXT = .*$/m, 'DISPLAY_CHANGE_TXT = "Could not apply display settings.\\nTry a different resolution."')
change('for i in range(0,8):', 'for i in range(0,10):')
// Keep labels, arrow buttons and volume markers aligned on the ten rows.
py = py.replaceAll(/i\s*\*\s*35/g, 'i*32')
change('gui.shellCmd  ( "TooltipArea",  300,  25, 320, 170 )', `gui.shellCmd("TooltipArea0",310,124,315,125)
gui.shellCmd("TooltipArea1",310,215,315,170)`)
change('onChange="changeValue(%i,-1)"%i, hint=PREFS_LABELS_TXT[i][1]', 'onChange="changeValue(%i,-1)"%i, hint=("#0#","#1#")[i>=4]+PREFS_LABELS_TXT[i][1]')
change('onChange="toggleSetting(%i)"%i, hint=PREFS_LABELS_TXT[i][1]', 'onChange="toggleSetting(%i,-1)"%i, hint="#1#"+PREFS_LABELS_TXT[i][1]')
change('def toggleSetting(setting):', `def availableSizes():
  sizes = [(0,0)]
  for w,h in ((800,600),(960,540),(1024,768),(1280,720),(1280,800),(1280,960),(1366,768),(1440,900),(1600,900),(1600,1200),(1680,1050),(1920,1080),(1920,1200),(1920,1440),(2560,1080),(2560,1440),(2560,1600),(3440,1440),(3840,2160)):
    if w <= desktopW-windowed*32 and h <= desktopH-windowed*96:
      sizes.append((w,h))
  return sizes

def toggleSetting(setting,step=1):`)
change('global ghostShadows,displayFullscreen,toggleCtrls', 'global ghostShadows,windowed,resolution,hudScale')
change(/  if setting == 7:[\s\S]*?  # Update gadgets/, `  if setting == 7:
    windowed = 1-windowed
    if resolution not in availableSizes():
      resolution = (0,0)
  if setting == 8:
    sizes = availableSizes()
    resolution = sizes[(sizes.index(resolution)+step)%len(sizes)]
  if setting == 9:
    hudScale = hudScales[(hudScales.index(hudScale)+step)%len(hudScales)]

  # Update gadgets`)
change(/  if displayFullscreen == 1:[\s\S]*?toggleCtrls\[1\].label = WINDOWED_TXT/, `  toggleCtrls[1].label = ("Borderless",WINDOWED_TXT)[windowed]
  if resolution == (0,0):
    toggleCtrls[2].label = "Auto"
  else:
    toggleCtrls[2].label = "%d x %d" % resolution
  if hudScale == "0":
    toggleCtrls[3].label = "Auto"
  else:
    toggleCtrls[3].label = hudScale+"%"`)
change(/displayFullscreen  = int\(prefSettings.*\noriginalDisplayMode = displayFullscreen/, `desktopW = int(prefSettings["WideDesktopW"])
desktopH = int(prefSettings["WideDesktopH"])
hudScales = ["0","100","125","150","200"]
hudScale = prefSettings.get("HUDScale","0")
if hudScale not in hudScales:
  hudScale = "0"
windowed = int(prefSettings.get("WideWindow","0") == "1")
resolution = (0,0)
for w,h in availableSizes():
  if (str(w),str(h)) == (prefSettings.get("WideWidth","0"),prefSettings.get("WideHeight","0")):
    resolution = (w,h)
originalDisplayMode = (windowed,resolution)`)
// Try the new window while the temporary settings are still on the stack.
// A failed resize leaves the menu open and Back can still discard the edit.
change('  # get rid of temporary settings', `  video = {"WideWindow":str(windowed),"WideWidth":str(resolution[0]),"WideHeight":str(resolution[1]),"HUDScale":hudScale}
  if (windowed,resolution) != originalDisplayMode:
    settings.write("Prefs",video)
    if gui.shellCmd("setViewport",-2,0,0):
      dlgBox(DISPLAY_CHANGE_TXT, type="OK", function=dlgAccept)
      return`)
change('def dlgAccept(result):\n  menu.goto("mainmenu")', 'def dlgAccept(result):\n  pass')
change(/  settings.write\("Prefs",\{"FullScreen".*\n/, '  settings.write("Prefs",video)\n')
change(/  if displayFullscreen != originalDisplayMode:[\s\S]*?    menu.goto\("mainmenu"\)/, '  menu.goto("mainmenu")')
// Only write unlocks if the separate developer dialog actually changed them.
change('  settings.write("Misc",', '  if originalUnlocks != (courseUnlock,charUnlock,bossUnlock):\n    settings.write("Misc",')
py += '\noriginalUnlocks = (courseUnlock,charUnlock,bossUnlock)\n'

// Append an aligned replacement record. Drop only the stale compiled
// OPTIONS.PYO index entry so the engine reads the updated Python source.
const data = Buffer.from(py.replaceAll('\n','\r\n'), 'latin1')
const record = Buffer.alloc(Math.ceil((24 + data.length) / 16) * 16)
pack.copy(record, 0, script.offset, script.offset + 24)
record.writeUInt32LE(data.length, 4)
data.copy(record, 24)
assert.equal(pack.length % 16, 0)
pack.writeUInt32LE(pack.length, script.index + 4)
const end = 20 + count * 8
pack.copyWithin(compiled.index, compiled.index + 8, end)
pack.fill(0, end - 8, end)
pack.writeUInt32LE(count - 1, 8)
fs.writeFileSync(destination, Buffer.concat([pack,record]), {flag:'wx'})
