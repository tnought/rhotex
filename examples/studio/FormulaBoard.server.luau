--!strict
-- Studio server bootstrapper mounted by examples.project.json in ServerScriptService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local examples = ReplicatedStorage:WaitForChild("RhoTeXExamples"):WaitForChild("examples")
local serverModule = examples:WaitForChild("PlayerFormulaBoardServer") :: ModuleScript
local PlayerFormulaBoardServer = require(serverModule) :: { start: () -> () -> () }

PlayerFormulaBoardServer.start()
