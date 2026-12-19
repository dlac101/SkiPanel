-- Money and loans. Verified live on CL9963 (2026-12-19):
--   AddFundsWithNotification(amount) changes the balance at once.
--   BP_RequestRepayLoan(index) is queued and applied on a later sim step (about a second),
--   and costs the loan's remaining balance.
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

-- Remembered across reloads: frozen = true while money is frozen (resume() freezes again from the balance).
local S = saved.get("money")

local function readLoans(econ)
    local loans = {}
    econ.ActiveLoans:ForEach(function(_, element)
        local loan = element:get()
        loans[#loans + 1] = { tier = loan.Tier, remaining = loan.RemainingBalance }
    end)
    return loans
end

function M.status()
    local econ = game.require("EconomySubsystem")
    local loans = readLoans(econ)
    local total = 0
    for _, loan in ipairs(loans) do total = total + loan.remaining end
    return string.format("Balance %s, %d loan(s) totalling %s",
        game.formatMoney(econ:GetBalance()), #loans, game.formatMoney(total))
end

-- Freeze state: while on, the balance never drops below `floor`; the floor rises with income.
local freezeHandle, floor = nil, nil

-- Live values for the Stream Deck link.
function M.state()
    local econ = game.require("EconomySubsystem")
    local loans = readLoans(econ)
    local total = 0
    for _, loan in ipairs(loans) do total = total + loan.remaining end
    return { balance = econ:GetBalance(), loans = #loans, loanTotal = total, frozen = freezeHandle ~= nil }
end

function M.addMoney(amount)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then error("amount must be a positive number") end
    local econ = game.require("EconomySubsystem")
    econ:AddFundsWithNotification(amount)
    return "Added " .. game.formatMoney(amount) .. ". Balance " .. game.formatMoney(econ:GetBalance())
end

-- Sets the balance to exactly `amount`. Raising uses AddFundsWithNotification (verified); lowering books
-- the difference as an "Other" expense with RequestExpense, which is untested and may be applied a moment
-- later, like loan repayments.
local EXPENSE_OTHER = 7 -- EExpenseCategory.Other
function M.setMoney(amount)
    amount = math.floor(tonumber(amount) or -1)
    if amount < 0 then error("amount must be a number >= 0") end
    local econ = game.require("EconomySubsystem")
    local diff = amount - econ:GetBalance()
    if diff > 0 then
        econ:AddFundsWithNotification(diff)
    elseif diff < 0 then
        econ:RequestExpense(-diff, EXPENSE_OTHER)
    end
    if floor ~= nil then floor = amount end
    return string.format("Balance set to %s (%s%s).", game.formatMoney(amount), diff >= 0 and "+" or "-",
        game.formatMoney(math.abs(diff)))
end

-- Freeze: every second, anything spent is added back, so the balance never goes down. Income still counts
-- and raises the floor. Each top-up goes through AddFundsWithNotification (untested: how noisy that is).
function M.freeze(on)
    if not on then
        if freezeHandle == nil then return "Money wasn't frozen." end
        pcall(CancelDelayedAction, freezeHandle)
        freezeHandle, floor = nil, nil
        S.frozen = nil
        saved.save()
        return "Money unfrozen: spending counts again."
    end
    if freezeHandle ~= nil then return "Money is already frozen at " .. game.formatMoney(floor) .. " or more." end
    local econ0 = game.require("EconomySubsystem")
    floor = econ0:GetBalance()
    -- The floor belongs to this resort: when another one loads, start again from its balance.
    local owner = econ0:GetAddress()
    freezeHandle = LoopInGameThreadWithDelay(1000, function()
        local econ = game.get("EconomySubsystem")
        if econ == nil then return end
        local balance = econ:GetBalance()
        local address = econ:GetAddress()
        if address ~= owner then
            owner, floor = address, balance
        elseif balance < floor then
            econ:AddFundsWithNotification(floor - balance)
        else
            floor = balance
        end
    end)
    S.frozen = true
    saved.save()
    return "Money frozen at " .. game.formatMoney(floor) .. ": spending is refunded, income still counts."
end

-- After a reload: freezes money again if it was frozen. Nil when it wasn't.
function M.resume()
    if not S.frozen then return nil end
    M.freeze(true)
    return "money frozen at " .. game.formatMoney(floor)
end

-- Pays off every loan for free: adds their total first, then repays them.
-- Repays from the last index down so earlier indices stay valid while the queue drains.
-- onDone(message) is called once the game has applied the repayments.
function M.payOffLoans(onDone)
    local econ = game.require("EconomySubsystem")
    local loans = readLoans(econ)
    if #loans == 0 then return "No loans to pay off." end

    local total = 0
    for _, loan in ipairs(loans) do total = total + loan.remaining end
    econ:AddFundsWithNotification(total)
    for index = #loans - 1, 0, -1 do econ:BP_RequestRepayLoan(index) end

    if onDone then
        ExecuteInGameThreadWithDelay(3000, function()
            local ok, msg = pcall(function()
                local left = readLoans(game.require("EconomySubsystem"))
                if #left == 0 then return "All loans paid off. " .. M.status() end
                return "Some loans are still open: " .. M.status()
            end)
            onDone(ok and msg or ("Loan check failed: " .. tostring(msg)))
        end)
    end
    return string.format("Paying off %d loan(s) (%s), covered by SkiPanel.", #loans, game.formatMoney(total))
end

return M
