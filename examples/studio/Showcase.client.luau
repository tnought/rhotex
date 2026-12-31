--!strict
-- Studio client bootstrapper mounted by examples.project.json in StarterPlayerScripts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local examples = ReplicatedStorage:WaitForChild("RhoTeXExamples"):WaitForChild("examples")
local showcaseModule = examples:WaitForChild("StudioShowcase") :: ModuleScript
local StudioShowcase = require(showcaseModule) :: { start: () -> () -> () }

StudioShowcase.start()
