--!strict
-- UIController: Root UI owner. Creates the ScreenGui structure, theme,
-- and exposes helper constructors used by all other UI controllers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local UIController = {}

export type Theme = {
    Background: Color3,
    Surface: Color3,
    SurfaceDark: Color3,
    Accent: Color3,
    AccentAlt: Color3,
    Success: Color3,
    Warning: Color3,
    Danger: Color3,
    TextPrimary: Color3,
    TextSecondary: Color3,
    Font: Enum.Font,
}

local Theme: Theme = {
    Background = Color3.fromRGB(16, 18, 26),
    Surface = Color3.fromRGB(28, 31, 44),
    SurfaceDark = Color3.fromRGB(20, 22, 32),
    Accent = Color3.fromRGB(99, 102, 241),
    AccentAlt = Color3.fromRGB(168, 85, 247),
    Success = Color3.fromRGB(74, 222, 128),
    Warning = Color3.fromRGB(251, 191, 36),
    Danger = Color3.fromRGB(248, 113, 113),
    TextPrimary = Color3.fromRGB(245, 245, 250),
    TextSecondary = Color3.fromRGB(160, 165, 180),
    Font = Enum.Font.Gotham,
}

local screenGui: ScreenGui? = nil

function UIController.getTheme(): Theme
    return Theme
end

function UIController.getScreenGui(): ScreenGui?
    return screenGui
end

-- Standard rounded, stroked frame factory used everywhere.
function UIController.createStyledFrame(parent: Instance, props: { [string]: any }): Frame
    local frame = Instance.new("Frame")
    frame.Name = props.Name or "Frame"
    frame.Size = props.Size or UDim2.fromScale(1, 1)
    frame.Position = props.Position or UDim2.fromScale(0, 0)
    frame.AnchorPoint = props.AnchorPoint or Vector2.new(0, 0)
    frame.BackgroundColor3 = props.Color or Theme.Surface
    frame.BackgroundTransparency = props.Transparency or 0
    frame.BorderSizePixel = 0
    frame.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, props.CornerRadius or 10)
    corner.Parent = frame

    if props.Stroke then
        local stroke = Instance.new("UIStroke")
        stroke.Color = props.StrokeColor or Theme.Accent
        stroke.Thickness = props.StrokeThickness or 1.5
        stroke.Transparency = props.StrokeTransparency or 0.4
        stroke.Parent = frame
    end

    return frame
end

function UIController.createTextLabel(parent: Instance, props: { [string]: any }): TextLabel
    local label = Instance.new(props.Class or "TextLabel")
    label.Name = props.Name or "Label"
    label.Size = props.Size or UDim2.fromScale(1, 1)
    label.Position = props.Position or UDim2.fromScale(0, 0)
    label.AnchorPoint = props.AnchorPoint or Vector2.new(0, 0)
    label.BackgroundTransparency = props.BackgroundTransparency or 1
    if props.Color then
        label.BackgroundColor3 = props.Color
    end
    label.Font = props.Font or Theme.Font
    label.Text = props.Text or ""
    label.TextColor3 = props.TextColor or Theme.TextPrimary
    label.TextSize = props.TextSize or 16
    label.TextScaled = props.TextScaled or false
    label.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
    label.TextTransparency = props.TextTransparency or 0
    label.Parent = parent
    return label
end

function UIController.createButton(parent: Instance, props: { [string]: any }): TextButton
    local button = Instance.new("TextButton")
    button.Name = props.Name or "Button"
    button.Size = props.Size or UDim2.fromScale(1, 1)
    button.Position = props.Position or UDim2.fromScale(0, 0)
    button.AnchorPoint = props.AnchorPoint or Vector2.new(0, 0)
    button.BackgroundColor3 = props.Color or Theme.Accent
    button.BackgroundTransparency = props.Transparency or 0
    button.BorderSizePixel = 0
    button.Font = props.Font or Theme.Font
    button.Text = props.Text or "Button"
    button.TextColor3 = props.TextColor or Theme.TextPrimary
    button.TextSize = props.TextSize or 16
    button.TextScaled = props.TextScaled or false
    button.AutoButtonColor = true
    button.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, props.CornerRadius or 8)
    corner.Parent = button

    if props.OnClick then
        button.MouseButton1Click:Connect(props.OnClick)
    end

    -- Subtle hover animation
    button.MouseEnter:Connect(function()
        TweenService:Create(button, TweenInfo.new(0.12), {
            BackgroundColor3 = props.Color and props.Color:Lerp(Color3.new(1, 1, 1), 0.15) or Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.15),
        }):Play()
    end)
    button.MouseLeave:Connect(function()
        TweenService:Create(button, TweenInfo.new(0.12), {
            BackgroundColor3 = props.Color or Theme.Accent,
        }):Play()
    end)

    return button
end

function UIController.Init(playerGui: PlayerGui)
    if screenGui then
        screenGui:Destroy()
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "MultiverseEmpireUI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.DisplayOrder = 10
    gui.Parent = playerGui

    screenGui = gui
    print("[UIController] Root UI initialized.")
end

return UIController
