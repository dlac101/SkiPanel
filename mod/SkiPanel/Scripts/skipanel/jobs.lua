-- Long work in small slices, so the game keeps drawing and the Stream Deck link keeps answering while it runs.
-- One job at a time. A job is a step function called once per tick on the game thread:
--   step(untilClock, note) -> nil to be called again, or the final message (a string) when it has finished.
-- It should hand back control once os.clock() passes untilClock. note(text) sends a progress line to whoever
-- started the job. An error ends the job and is reported the same way.
-- Before this, placing lights or snowblowers along a long trail ran in one call and held the game thread for
-- many seconds (the deck showed "offline", 2026-12-21 and 2026-12-27).
local M = {}

M.TICK_MS = 25
M.BUDGET_S = 0.012 -- of each tick; about a third of a frame at 30 fps

local current = nil -- { name, step, reply }
local looping = false

-- The running job's name, or nil.
function M.busy()
    return current and current.name or nil
end

local function tick()
    local job = current
    if job == nil then return false end
    local ok, result = pcall(job.step, os.clock() + M.BUDGET_S, job.reply)
    if not ok then
        current = nil
        pcall(job.reply, job.name .. " stopped: " .. tostring(result))
    elseif result ~= nil then
        current = nil
        pcall(job.reply, tostring(result))
    end
    return false
end
M._tick = tick -- for tests

-- Starts a job. Raises when another is still running.
function M.start(name, step, reply)
    if current ~= nil then
        error("Still busy with " .. current.name .. ". Try again when that has finished.", 0)
    end
    current = { name = name, step = step, reply = reply or function() end }
    if not looping then
        looping = true
        LoopInGameThreadWithDelay(M.TICK_MS, tick)
    end
end

return M
