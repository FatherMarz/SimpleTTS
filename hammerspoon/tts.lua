-- Kokoro TTS Hammerspoon module.
--
-- Drop-in usage:
--   require("tts")
--
-- Defaults:
--   Cmd+I        speak current selection
--   Cmd+Shift+I  stop playback
--   Menubar      voice + speed picker, test, restart
--
-- To change hotkeys, edit SPEAK_KEY / STOP_KEY below or fork the module.

local TTS_URL = "http://127.0.0.1:8765"

local SPEAK_KEY = { mods = { "cmd" },          key = "i" }
local STOP_KEY  = { mods = { "cmd", "shift" }, key = "i" }

local state = {
  voice = "af_heart",
  speed = 1.0,
  voices = {},
}

local function postJson(path, payload, cb)
  hs.http.asyncPost(
    TTS_URL .. path,
    hs.json.encode(payload or {}),
    { ["Content-Type"] = "application/json" },
    cb or function() end
  )
end

local function syncVoices()
  hs.http.asyncGet(TTS_URL .. "/voices", nil, function(status, body)
    if status ~= 200 then return end
    local ok, v = pcall(hs.json.decode, body)
    if ok and v and v.voices then state.voices = v.voices end
  end)
end

local function syncConfig()
  hs.http.asyncGet(TTS_URL .. "/config", nil, function(status, body)
    if status ~= 200 then return end
    local ok, c = pcall(hs.json.decode, body)
    if ok and c then
      state.voice = c.voice or state.voice
      state.speed = c.speed or state.speed
    end
  end)
end

local function setVoice(v)
  state.voice = v
  postJson("/config", { voice = v })
end

local function setSpeed(s)
  state.speed = s
  postJson("/config", { speed = s })
end

local function testCurrentVoice()
  postJson("/speak", {
    text = "This is " .. state.voice .. " at " .. string.format("%.1f", state.speed) .. " times speed.",
  })
end

local function speakSelection()
  local saved = hs.pasteboard.getContents()
  hs.pasteboard.clearContents()
  hs.eventtap.keyStroke({ "cmd" }, "c", 0)
  hs.timer.usleep(180000)
  local text = hs.pasteboard.getContents()

  if saved ~= nil then hs.pasteboard.setContents(saved) end

  if not text or text:gsub("%s+", "") == "" then
    hs.alert.show("TTS: nothing selected")
    return
  end
  if #text > 8000 then
    text = text:sub(1, 8000)
    hs.alert.show("TTS: selection truncated to 8000 chars")
  end

  postJson("/speak", { text = text }, function(status)
    if status ~= 200 then hs.alert.show("TTS error " .. tostring(status)) end
  end)
end

local function stopSpeech()
  postJson("/stop", {})
  hs.alert.show("Stopped", 0.4)
end

-- ─── Menubar ───────────────────────────────────────────────

local LANG_GROUPS = {
  { prefix = "af_", label = "English (US), Female" },
  { prefix = "am_", label = "English (US), Male" },
  { prefix = "bf_", label = "English (UK), Female" },
  { prefix = "bm_", label = "English (UK), Male" },
  { prefix = "ef_", label = "Spanish, Female" },
  { prefix = "em_", label = "Spanish, Male" },
  { prefix = "ff_", label = "French, Female" },
  { prefix = "hf_", label = "Hindi, Female" },
  { prefix = "hm_", label = "Hindi, Male" },
  { prefix = "if_", label = "Italian, Female" },
  { prefix = "im_", label = "Italian, Male" },
  { prefix = "jf_", label = "Japanese, Female" },
  { prefix = "jm_", label = "Japanese, Male" },
  { prefix = "pf_", label = "Portuguese (BR), Female" },
  { prefix = "pm_", label = "Portuguese (BR), Male" },
  { prefix = "zf_", label = "Mandarin, Female" },
  { prefix = "zm_", label = "Mandarin, Male" },
}

local SPEEDS = { 0.7, 0.8, 0.9, 1.0, 1.1, 1.2, 1.3, 1.5, 1.75, 2.0 }

local function buildVoiceSubmenu()
  local out = {}
  for _, g in ipairs(LANG_GROUPS) do
    local items = {}
    for _, v in ipairs(state.voices) do
      if v:sub(1, #g.prefix) == g.prefix then
        local voiceName = v
        table.insert(items, {
          title = voiceName,
          checked = (voiceName == state.voice),
          fn = function() setVoice(voiceName); testCurrentVoice() end,
        })
      end
    end
    if #items > 0 then
      table.insert(out, { title = g.label, menu = items })
    end
  end
  return out
end

local function buildSpeedSubmenu()
  local out = {}
  for _, s in ipairs(SPEEDS) do
    local speed = s
    table.insert(out, {
      title = string.format("%.2fx", speed),
      checked = (math.abs(speed - state.speed) < 0.01),
      fn = function() setSpeed(speed) end,
    })
  end
  return out
end

local function buildMenu()
  syncConfig()
  return {
    { title = "Voice: " .. state.voice, disabled = true },
    { title = string.format("Speed: %.2fx", state.speed), disabled = true },
    { title = "-" },
    { title = "Voice", menu = buildVoiceSubmenu() },
    { title = "Speed", menu = buildSpeedSubmenu() },
    { title = "-" },
    { title = "Test current voice", fn = testCurrentVoice },
    { title = "Stop playback", fn = stopSpeech },
    { title = "-" },
    { title = "Open server log", fn = function()
        hs.execute("open " .. os.getenv("HOME") .. "/.local/tts/server.log")
    end },
    { title = "Restart server", fn = function()
        hs.execute("launchctl kickstart -k gui/$(id -u)/local.kokoro-hotkey")
        hs.alert.show("TTS server restarting", 0.6)
        hs.timer.doAfter(2, function() syncConfig(); syncVoices() end)
    end },
    { title = "Reload Hammerspoon", fn = function() hs.reload() end },
  }
end

local menubar = hs.menubar.new()
if menubar then
  menubar:setTitle("TTS")
  menubar:setTooltip("Local Kokoro TTS")
  menubar:setMenu(buildMenu)
end

-- ─── Hotkeys ───────────────────────────────────────────────

hs.hotkey.bind(SPEAK_KEY.mods, SPEAK_KEY.key, speakSelection)
hs.hotkey.bind(STOP_KEY.mods, STOP_KEY.key, stopSpeech)

-- ─── Init ──────────────────────────────────────────────────

syncVoices()
syncConfig()

return {
  speakSelection = speakSelection,
  stop = stopSpeech,
  setVoice = setVoice,
  setSpeed = setSpeed,
  test = testCurrentVoice,
}
