local base64 = require("base64")
local sha = require("sha2")
local dkjson = require "dkjson"

local scopesOAuth = {
	"account:profile",
	"account:leagues",
	"account:characters",
	"account:trade"
}

local filename = "poe_api_response.json"

---@class PoEAPI
local PoEAPIClass = newClass("PoEAPI")

function PoEAPIClass:PoEAPI(authToken, refreshToken, tokenExpiry)
	self.authToken = authToken
	self.refreshToken = refreshToken
	self.tokenExpiry = tokenExpiry or 0
	self.baseUrl = "https://api.pathofexile.com"
	self.rateLimiter = new("TradeQueryRateLimiter"):TradeQueryRateLimiter()

	self.ERROR_NO_AUTH = "No auth token"
	return self
end


--- @param callback fun(valid: bool, updateSettings: bool, authError: string?)
--- @param timeout? number
function PoEAPIClass:ValidateAuth(callback, timeout)
	-- make a call for profile if not error we are good
	-- if error 401 then try to recreate the token with 
	if self.authToken and self.refreshToken and self.tokenExpiry then
		ConPrintf("Validating auth token")
		if self.tokenExpiry < os.time() then
			ConPrintf("Auth token expired")
			-- here recreate the token with the refresh_token
			local formText = "client_id=pob&grant_type=refresh_token&refresh_token=" .. self.refreshToken
			launch:DownloadPage("https://www.pathofexile.com/oauth/token", function (response, errMsg)
				ConPrintf("Recreating auth token")
				if errMsg then
					ConPrintf("Failed to recreate auth token: %s", errMsg)
					callback(false, false, errMsg)
					return
				end
				-- Do not replace either credential until the entire rotation
				-- succeeded. A truncated proxy response is not a revoked grant.
				local body = type(response) == "table" and type(response.body) == "string" and response.body or ""
				local responseLua, offset, decodeError = dkjson.decode(body)
				if decodeError or body:find("%S", offset) or type(responseLua) ~= "table"
					or type(responseLua.access_token) ~= "string" or not responseLua.access_token:match("%S")
					or type(responseLua.refresh_token) ~= "string" or not responseLua.refresh_token:match("%S")
					or type(responseLua.expires_in) ~= "number" or responseLua.expires_in <= 0 or responseLua.expires_in == math.huge then
					callback(false, false, "Invalid OAuth token response")
					return
				end
				self.authToken = responseLua.access_token
				self.refreshToken = responseLua.refresh_token
				self.tokenExpiry = os.time() + responseLua.expires_in
				callback(true, true)
			end, { body = formText, timeout = timeout })
		else
			callback(true, false)
		end
	else
		callback(false, false)
	end
end


--- @param secret string
local function base64_encode(secret)
	return base64.encode(secret):gsub("+","-"):gsub("/","_"):gsub("=$", "")
end

--- resets current authorization details
function PoEAPIClass:ResetDetails()
	self.authToken = nil
	self.refreshToken = nil
	self.tokenExpiry = nil
	self:UpdateMain()
end

--- updates main so that API details are saved across restarts
function PoEAPIClass:UpdateMain()
	main.lastToken = self.authToken
	main.lastRefreshToken = self.refreshToken
	main.tokenExpiry = self.tokenExpiry
	main:SaveSettings()
end

--- @param callback fun(response: table?, errCode: string?, updateSettings: boolean)
function PoEAPIClass:FetchAuthToken(callback)
	math.randomseed(os.time())
	local secret = math.random(2^32-1)
	local code_verifier = base64_encode(tostring(secret))
	local code_challenge = base64_encode(sha.hex_to_bin(sha.sha256(code_verifier)))

	-- 16 character hex string
	local initialState = string.gsub('xxxxxxxxxxxxxxxx', 'x', function()
		return string.format('%x', math.random(0, 0xf))
	end)

	local authUrl = string.format(
		"https://www.pathofexile.com/oauth/authorize?client_id=pob&response_type=code&scope=%s&state=%s&code_challenge=%s&code_challenge_method=S256"
		,table.concat(scopesOAuth, "%20")
		,initialState
		,code_challenge
	)

	local server = io.open("LaunchServer.lua", "r")
	local id = LaunchSubScript(server:read("*a"), "", "ConPrintf,OpenURL,Copy", authUrl)
	if id then
		launch.subScripts[id] = {
			type = "DOWNLOAD",
			callback = function(code, errMsg, state, port)
				if not code then
					ConPrintf("Failed to get code from server: %s", errMsg)
					self:ResetDetails()
					callback(nil, errMsg or self.ERROR_NO_AUTH, true)
					return
				end

				if initialState ~= state then
					ConPrintf("OAuth state mismatch during authentication")
					self.authToken = nil
					self.refreshToken = nil
					self.tokenExpiry = nil
					callback(nil, "OAuth state mismatch", true)
					return
				end
				local formText = "client_id=pob&grant_type=authorization_code&code=" .. code .. "&redirect_uri=http://localhost:" .. port .. "&scope=" .. table.concat(scopesOAuth, " ") .. "&code_verifier=" .. code_verifier
				launch:DownloadPage("https://www.pathofexile.com/oauth/token", function (response, errMsg)
					if errMsg then
						ConPrintf("Failed to get token from server: " .. errMsg)
						self:ResetDetails()
						callback(nil, errMsg, true)
						return
					end
					local responseLua = dkjson.decode(response.body)
					self.authToken = responseLua.access_token
					self.refreshToken = responseLua.refresh_token
					self.tokenExpiry = os.time() + responseLua.expires_in
					SetForeground()
					callback()
				end, { body = formText })
			end
		}
	end
end

--- @param endpoint string
--- @param callback fun(response: table, errorMsg: string, updateSettings: bool)
--- @param background? boolean
--- @param retried? boolean
function PoEAPIClass:DownloadWithRefresh(endpoint, callback, background, retried)
	local timeout = background and 15 or nil
	self:ValidateAuth(function(valid, updateSettings, authError)
		if not valid then
			if authError and authError ~= "Response code: 400" and authError ~= "Response code: 401" and authError ~= "Response code: 403" then
				callback(nil, authError)
				return
			end
			-- Clean info about token and refresh token
			self:ResetDetails()
			callback(nil, self.ERROR_NO_AUTH, true)
			return
		end

		launch:DownloadPage( self.baseUrl .. endpoint, function (response, errMsg)
			if errMsg == "Response code: 401" and not retried then
				-- try once again with refresh token
				self.tokenExpiry = 0
				self:DownloadWithRefresh(endpoint, callback, background, true)
			else
				if errMsg then
					ConPrintf("Failed to download %s: %s", endpoint, errMsg)
				elseif response and response.body and not background then
					-- create the file and log the name file
					local file = io.open(filename, "w")
					if file then
						file:write(response.body)
						file:close()
					end
					ConPrintf("Download %s:\n%s\n", endpoint, filename)
				end
				callback(response, errMsg, updateSettings)
			end
		end, { header = "Authorization: Bearer " .. self.authToken, timeout = timeout })
	end, timeout)
end

--- @alias DownloadCallback fun(timeOrBody: string|integer|nil, err: string?, updateSettings: boolean?)
--- @param policy string
--- @param url string
--- @param callback DownloadCallback
--- @param background? boolean
function PoEAPIClass:DownloadWithRateLimit(policy, url, callback, background)
	local now = os.time()
	local timeNext = self.rateLimiter:NextRequestTime(policy, now)
	if now >= timeNext then
		local requestId = self.rateLimiter:InsertRequest(policy)
		local onComplete = function(response, errMsg, updateSettings)
			self.rateLimiter:FinishRequest(policy, requestId)
			if not response then
				-- No response to read rate limits from, e.g. the auth token could not be refreshed
				callback(nil, errMsg, updateSettings)
				return
			end
			self.rateLimiter:UpdateFromHeader(response.header, policy)
			if errMsg == "Response code: 429" then
				timeNext = self.rateLimiter:NextRequestTime(policy)
				callback(timeNext, errMsg, updateSettings)
				return
			end
			callback(response.body, errMsg, updateSettings)
		end
		self:DownloadWithRefresh(url, onComplete, background)
	else
		callback(timeNext, "Response code: 429")
	end
end

---Fetches character list from PoE's OAuth api
---@param realm string Realm to fetch the list from (always poe2)
---@param callback DownloadCallback
function PoEAPIClass:DownloadCharacterList(realm, callback, background)
	self:DownloadWithRateLimit("character-list-request-limit-poe2", "/character" .. (realm == "pc" and "" or "/" .. realm), callback, background)
end


---Fetches character from PoE's OAuth api
---@param realm string Realm to fetch the character from (always poe2)
---@param name string Character name to fetch
---@param callback DownloadCallback
---@param background? boolean
function PoEAPIClass:DownloadCharacter(realm, name, callback, background)
	self:DownloadWithRateLimit("character-request-limit-poe2", "/character" .. (realm == "pc" and "" or "/" .. realm) .. "/" .. urlEncode(name), callback, background)
end
