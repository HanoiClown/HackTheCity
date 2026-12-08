-- Private test artifact only. Read-only presentation of server diagnostic status.
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "HTCPrivateSaveDiagnostic"
gui.ResetOnSpawn = false
gui.DisplayOrder = 500
gui.Parent = player:WaitForChild("PlayerGui")
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(.5, 0)
panel.Position = UDim2.new(.5, 0, 0, 72)
panel.Size = UDim2.new(.9, 0, 0, 182)
panel.BackgroundColor3 = Color3.fromRGB(10, 20, 32)
panel.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 16)
corner.Parent = panel
local title = Instance.new("TextLabel")
title.Position = UDim2.fromOffset(18, 12)
title.Size = UDim2.new(1, -36, 0, 40)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 24
title.TextColor3 = Color3.fromRGB(90, 255, 180)
title.Text = "PRIVATE CLOUD SAVE TEST — LOADING"
title.Parent = panel
local detail = Instance.new("TextLabel")
detail.Position = UDim2.fromOffset(20, 58)
detail.Size = UDim2.new(1, -40, 1, -72)
detail.BackgroundTransparency = 1
detail.TextWrapped = true
detail.Font = Enum.Font.Gotham
detail.TextSize = 18
detail.TextColor3 = Color3.fromRGB(230, 240, 250)
detail.Text = "Waiting for the production datastore profile…"
detail.Parent = panel
local function update()
    local phase = player:GetAttribute("PersistenceTestPhase")
    if not phase then return end
    title.Text = phase
    detail.Text = player:GetAttribute("PersistenceTestMessage") or ""
    print("[HTC LIVE SAVE CLIENT] " .. phase .. " | " .. detail.Text)
    title.TextColor3 = phase == "FAIL" and Color3.fromRGB(255, 70, 100) or Color3.fromRGB(90, 255, 180)
end
player:GetAttributeChangedSignal("PersistenceTestPhase"):Connect(update)
player:GetAttributeChangedSignal("PersistenceTestMessage"):Connect(update)
update()
