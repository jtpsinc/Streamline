-- Streamline: small extras.
local _, ns = ...

ns.On("DUEL_REQUESTED", function(_, challenger)
    if not ns.db.declineDuels then return end
    CancelDuel()
    StaticPopup_Hide("DUEL_REQUESTED")
    ns.Count("duelsDeclined")
    ns.Print("Declined a duel from " .. (challenger or "someone") .. ".")
end)
