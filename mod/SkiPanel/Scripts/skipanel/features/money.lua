-- Money and loans. Verified live on CL9963 (2026-12-19):
--   AddFundsWithNotification(amount) changes the balance at once.
--   BP_RequestRepayLoan(index) is queued and applied on a later sim step (about a second),
--   and costs the loan's remaining balance.
local game = require("skipanel.game")

local M = {}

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

-- Live values for the Stream Deck link.
function M.state()
    local econ = game.require("EconomySubsystem")
    local loans = readLoans(econ)
    local total = 0
    for _, loan in ipairs(loans) do total = total + loan.remaining end
    return { balance = econ:GetBalance(), loans = #loans, loanTotal = total }
end

function M.addMoney(amount)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then error("amount must be a positive number") end
    local econ = game.require("EconomySubsystem")
    econ:AddFundsWithNotification(amount)
    return "Added " .. game.formatMoney(amount) .. ". Balance " .. game.formatMoney(econ:GetBalance())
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
