--!strict
-- Posing R15 characters from code: finding their joints and writing angles. Shared by the action
-- animations (ActionController) and the pistol's (ShootingAnimation).

local Rig = {}

-- Motor6D or AnimationConstraint
export type Joint = any
export type Pose = { [string]: CFrame }

-- part that holds each R15 joint
local JOINT_PARTS: { [string]: string } = {
	Root = "LowerTorso",
	Waist = "UpperTorso",
	Neck = "Head",
	LeftShoulder = "LeftUpperArm",
	RightShoulder = "RightUpperArm",
	LeftElbow = "LeftLowerArm",
	RightElbow = "RightLowerArm",
	LeftWrist = "LeftHand",
	RightWrist = "RightHand",
	LeftHip = "LeftUpperLeg",
	RightHip = "RightUpperLeg",
	LeftKnee = "LeftLowerLeg",
	RightKnee = "RightLowerLeg",
	LeftAnkle = "LeftFoot",
	RightAnkle = "RightFoot",
}

-- Degrees. Arms hang down at 0: x = 90 points them forward. Positive x on the waist or neck leans
-- back, negative bends forward. Y turns a raised limb across the body.
function Rig.rot(x: number, y: number?, z: number?): CFrame
	return CFrame.fromEulerAnglesYXZ(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end

function Rig.motorsOf(character: Model): { [string]: Joint }
	local motors: { [string]: Joint } = {}
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return motors
	end
	for joint, partName in JOINT_PARTS do
		local part = character:FindFirstChild(partName)
		local motor = part and part:FindFirstChild(joint)
		if motor and (motor:IsA("Motor6D") or motor:IsA("AnimationConstraint")) then
			motors[joint] = motor
		end
	end
	return motors
end

function Rig.smooth(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

return Rig
