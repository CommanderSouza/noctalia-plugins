--!nonstrict
-- The owl and her owlets. Drawn for this plugin; see "The character" in README.md.
local M = { WIDTH = 13, HEIGHT = 12 } -- 11 rows of owl, and one above to hop into

local HEAD = {
  ".B.........B.",
  ".BBB.....BBB.",
  ".BSSSBBBSSSB.",
  ".SSSSSBSSSSS.",
  ".SSSSSTSSSSS.",
  ".SSSSSTSSSSS.",
  ".BSSSBTBSSSB.",
}
local BACK = { -- the back of her head, halfway through turning it
  ".B.........B.",
  ".BBB.....BBB.",
  ".BBBBBBBBBBB.",
  ".BBSBBBBBSBB.",
  ".BBBSBBBSBBB.",
  ".BBBBSBSBBBB.",
  ".BBBBBSBBBBB.",
}
local BODY = {
  ".BBSBSBSBSBB.",
  ".BSBSBSBSBSB.",
  ".BBBBBBBBBBB.",
  "...TT...TT...",
}
local EYES = {
  open = { "EEE", "EEE", "EEE" },
  blink = { "...", "EEE", "..." },
  sleep = { "...", "E.E", ".E." },
  happy = { ".E.", "E.E", "..." },
  dizzy = { "E.E", ".E.", "E.E" },
}

-- pose: eyes, lookX/lookY (-1..1), left/right wing (0 down, 1 out, 2 up), hop, breathe, back, yawn, phones
function M.draw(canvas, x, y, pose)
  local top = y + (pose.hop and 0 or 1)
  local head = top + (pose.breathe and 1 or 0) -- breathing: the head sinks a little into the feathers
  canvas:sprite(BODY, x, top + 7)
  canvas:sprite(pose.back and BACK or HEAD, x, head)
  if not pose.back then
    local eyes = EYES[pose.eyes or "open"]
    for _, ex in ipairs({ x + 2, x + 8 }) do
      canvas:sprite(eyes, ex, head + 3)
      if eyes == EYES.open then canvas:dot(ex + 1 + (pose.lookX or 0), head + 4 + (pose.lookY or 0), "W") end
    end
    if pose.yawn then
      canvas:rect(x + 5, head + 5, 3, 1, "T")
      canvas:rect(x + 5, head + 6, 3, 2, "E")
    end
  end
  if pose.phones then
    canvas:rect(x + 4, head, 5, 1, "W")
    canvas:rect(x, head + 3, 1, 3, "W")
    canvas:rect(x + 12, head + 3, 1, 3, "W")
  end
  for side, wing in pairs({ [x] = pose.left or 0, [x + 12] = pose.right or 0 }) do
    local at = ({ [0] = 7, 6, 3 })[wing]
    canvas:rect(side, top + at, 1, wing == 2 and 5 or 2, "B")
  end
end

M.OWLET_WIDTH, M.OWLET_HEIGHT = 5, 6

local OWLET = { -- no ear tufts yet
  ".BBB.",
  "SSBSS",
  "SETES",
  "BSBSB",
  ".BBB.",
}

-- state: running | completed | failed | stopped
function M.owlet(canvas, x, y, state, k)
  local up = 0
  if state == "completed" then
    up = k % 4 < 2 and 1 or 0
  elseif state == "running" and k % 6 < 3 then
    up = 1
  end
  -- One row short: she stands on her feet, and hops into the row above.
  local top = y + (up == 1 and 0 or 1)
  canvas:sprite(OWLET, x, top)
  if state == "failed" or state == "stopped" then
    -- Eyes shut, and her colours gone: red for a failure, grey when somebody stopped her.
    canvas:sprite({ ".###.", "..#..", ".....", "#.#.#", ".###." }, x, top, state == "failed" and "R" or "O")
    canvas:sprite({ ".....", "##.##", "##.##", ".#.#.", "....." }, x, top, "L")
  elseif state == "completed" or k % 29 == 0 then
    canvas:dot(x + 1, top + 2, "S")
    canvas:dot(x + 3, top + 2, "S")
  end
end

return M
