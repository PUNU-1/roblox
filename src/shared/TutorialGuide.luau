--!strict
-- Pure decisions shared by the guide and its regression tests.
local Config = require(script.Parent:WaitForChild("Config"))
type Step = Config.TutorialStep
local Guide = {}

function Guide.steps(phase: string, night: number, role: string): { Step }
	local steps: { Step } = {}
	for _, segment in Config.Tutorial.Segments do
		if segment.Phase == phase and segment.Night == night then
			for _, step in segment.Steps do
				if not step.Role or role == step.Role then
					table.insert(steps, step)
				end
			end
		end
	end
	return steps
end

function Guide.evaluate(step: Step, elapsed: number, achieved: boolean): string
	if achieved and step.Done ~= "Info" then
		return "done"
	end
	if step.Seconds and elapsed >= step.Seconds then
		return "advance"
	end
	return "wait"
end

function Guide.shopHint(spent: number, money: number, touch: boolean): string
	if spent > 0 then
		return if touch then "Contribution received! Tap X to return to the hall." else "Contribution received! Press B to return to the hall."
	end
	if money <= 0 then return "Visitors pay at the door. Wait for your first ticket." end
	return "Pick an exhibit. BUY or PUT IN opens a choice of amounts."
end

function Guide.closing(phase: string, night: number, seconds: number): boolean
	return phase == "Day" and night == 1 and seconds > 0 and seconds <= Config.Tourists.LeaveBeforeNightSeconds
end

return Guide
