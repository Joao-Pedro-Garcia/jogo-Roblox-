--!strict
-- Registro dos controladores do cliente. Main preenche; os outros só leem. Ver ClientApi.luau.
local ClientApi = require(script.Parent.ClientApi)
local Registry = {
	Order = {
		"State",
		"Input",
		"UI",
		"Audio",
		"Fx",
		"Lights",
		"Detail",
		"CameraFx",
		"Movement",
		"Viewmodel",
		"Interaction",
		"DoorView",
		"Ambience",
		"Perception",
		"CreatureView",
		"CaptureView",
		"Crew3D",
		"HideView",
		"Spectator",
	},
}
return (Registry :: any) :: ClientApi.Controllers
