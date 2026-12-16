-- Directory and join window poll this shared cache. Never block UI updates on a network lookup.
local player = game:GetService("Players").LocalPlayer
local pending: { [number]: boolean } = {}
local cache: { [number]: { value: boolean, expires: number } } = {}

return function(creator: number?, access: string?): boolean?
	if access ~= "Friends" or not creator or player.UserId == creator then return nil end
	local entry = cache[creator]
	if entry and entry.expires > os.clock() then return entry.value end
	if not pending[creator] then
		pending[creator] = true
		task.spawn(function()
			local ok, friends = pcall(player.IsFriendsWithAsync, player, creator)
			pending[creator] = nil
			cache[creator] = { value = ok and friends == true, expires = os.clock() + (if ok then 120 else 5) }
		end)
	end
	return if entry then entry.value else nil
end
