describe("PoEAPI auth", function()
	local originalLaunchSubScript
	local originalDownloadPage
	local originalSubScripts

	before_each(function()
		originalLaunchSubScript = _G.LaunchSubScript
		originalDownloadPage = launch.DownloadPage
		originalSubScripts = launch.subScripts
		launch.subScripts = { }
	end)

	after_each(function()
		_G.LaunchSubScript = originalLaunchSubScript
		launch.DownloadPage = originalDownloadPage
		launch.subScripts = originalSubScripts
	end)

	it("passes token exchange errors to the auth callback #auth", function()
		local authState
		local exportedFunctions
		_G.LaunchSubScript = function(_, _, exports, authUrl)
			exportedFunctions = exports
			authState = authUrl:match("state=([^&]+)")
			return 123
		end
		launch.DownloadPage = function(_, url, callback)
			assert.are.equals("https://www.pathofexile.com/oauth/token", url)
			callback(nil, "SSL connect error")
		end

		local api = new("PoEAPI"):PoEAPI()
		local callbackArgs
		api:FetchAuthToken(function(response, errMsg, updateSettings)
			callbackArgs = {
				response = response,
				errMsg = errMsg,
				updateSettings = updateSettings,
			}
		end)

		assert.is_not_nil(authState)
		assert.are.equals("ConPrintf,OpenURL,Copy", exportedFunctions)
		assert.is_not_nil(launch.subScripts[123])
		launch.subScripts[123].callback("auth-code", nil, authState, 12345)

		assert.is_nil(callbackArgs.response)
		assert.are.equals("SSL connect error", callbackArgs.errMsg)
		assert.True(callbackArgs.updateSettings)
		assert.is_nil(api.authToken)
	end)

	it("reports OAuth state mismatches without exchanging a token", function()
		_G.LaunchSubScript = function()
			return 123
		end
		launch.DownloadPage = function()
			error("token exchange should not run for mismatched OAuth state")
		end

		local api = new("PoEAPI"):PoEAPI()
		local callbackArgs
		api:FetchAuthToken(function(response, errMsg, updateSettings)
			callbackArgs = {
				response = response,
				errMsg = errMsg,
				updateSettings = updateSettings,
			}
		end)

		assert.is_not_nil(launch.subScripts[123])
		launch.subScripts[123].callback("auth-code", nil, "wrong-state", 12345)

		assert.is_nil(callbackArgs.response)
		assert.are.equals("OAuth state mismatch", callbackArgs.errMsg)
		assert.True(callbackArgs.updateSettings)
		assert.is_nil(api.authToken)
	end)

	it("reports a failed token refresh to rate-limited requests instead of crashing #auth", function()
		launch.DownloadPage = function(_, url, callback)
			assert.are.equals("https://www.pathofexile.com/oauth/token", url)
			callback(nil, "Response code: 400")
		end

		-- An expired access token whose refresh token is rejected
		local api = new("PoEAPI"):PoEAPI("expired-token", "revoked-refresh-token", os.time() - 60)
		local callbackArgs
		api:DownloadCharacterList("poe2", function(body, errMsg)
			callbackArgs = { body = body, errMsg = errMsg }
		end)

		assert.is_not_nil(callbackArgs)
		assert.is_nil(callbackArgs.body)
		assert.are.equals(api.ERROR_NO_AUTH, callbackArgs.errMsg)
		assert.is_nil(api.authToken)
		-- After signing in again, the next request must not be blocked by the failed one
		local now = os.time()
		assert.are.equals(now, api.rateLimiter:NextRequestTime("character-list-request-limit-poe2", now))
	end)

	it("keeps the previous credentials on malformed or incomplete OAuth renewal responses", function()
		local expiry = os.time() - 60
		local api = new("PoEAPI"):PoEAPI("previous-token", "previous-refresh", expiry)
		for _, invalid in ipairs({
			{ }, { body = "<html>upstream unavailable" }, { body = '{"access_token":"partial"' },
			{ body = '{"access_token":"partial","refresh_token":"rotated","expires_in":3600} invalid' },
			{ body = '{"access_token":"partial","refresh_token":"","expires_in":3600}' },
			{ body = '{"access_token":"partial","refresh_token":"rotated"}' },
			{ body = '{"access_token":"partial","refresh_token":"rotated","expires_in":"invalid"}' },
		}) do
			launch.DownloadPage = function(_, url, callback)
				assert.are.equal("https://www.pathofexile.com/oauth/token", url)
				callback(invalid)
			end
			local function verify(download)
				local called = false
				download(function(body, errMsg, updateSettings)
					assert.is_nil(body)
					assert.are.equal("Invalid OAuth token response", errMsg)
					assert.is_falsy(updateSettings)
					called = true
				end)
				assert.is_true(called)
				assert.are.equal("previous-token", api.authToken)
				assert.are.equal("previous-refresh", api.refreshToken)
				assert.are.equal(expiry, api.tokenExpiry)
			end
			verify(function(callback) api:DownloadCharacter("poe2", "TestCharacter", callback, true) end)
			verify(function(callback) api:DownloadCharacterList("poe2", callback) end)
		end
	end)

	it("refreshes an expired token and encodes Unicode names for background character imports", function()
		local urls = { }
		launch.DownloadPage = function(_, url, callback, params)
			table.insert(urls, url)
			assert.are.equal(15, params.timeout)
			if url == "https://www.pathofexile.com/oauth/token" then
				callback({ body = '{"access_token":"new-token","refresh_token":"new-refresh-token","expires_in":3600}' })
			else
				assert.are.equal("Authorization: Bearer new-token", params.header)
				callback({ body = '{"character":{}}', header = "HTTP/2 200\r\n" })
			end
		end
		local api = new("PoEAPI"):PoEAPI("expired-token", "refresh-token", os.time() - 60)
		local response, updated
		api:DownloadCharacter("poe2", "剣士", function(body, errMsg, updateSettings)
			assert.is_nil(errMsg)
			response = body
			updated = updateSettings
		end, true)
		assert.are.same({
			"https://www.pathofexile.com/oauth/token",
			"https://api.pathofexile.com/character/poe2/%E5%89%A3%E5%A3%AB",
		}, urls)
		assert.are.equal('{"character":{}}', response)
		assert.is_true(updated)
	end)

	it("returns the API's retry time for a rate-limited character refresh", function()
		launch.DownloadPage = function(_, _, callback)
			callback({ body = "", header = "HTTP/2 429\r\nRetry-After: 75\r\n" }, "Response code: 429")
		end
		local api = new("PoEAPI"):PoEAPI("token", "refresh-token", os.time() + 3600)
		local retryTime, requestError
		local before = os.time()
		api:DownloadCharacter("poe2", "TestCharacter", function(body, errMsg)
			retryTime = body
			requestError = errMsg
		end, true)
		assert.are.equal("Response code: 429", requestError)
		assert.is_true(retryTime >= before + 75)
		assert.is_true(retryTime <= os.time() + 75)
	end)

	it("tries a rejected character request at most once after renewing credentials", function()
		local requests = 0
		local renewals = 0
		launch.DownloadPage = function(_, url, callback)
			if url == "https://www.pathofexile.com/oauth/token" then
				renewals = renewals + 1
				assert.are.equal(1, renewals)
				callback({ body = '{"access_token":"new-token","refresh_token":"new-refresh-token","expires_in":3600}' })
			else
				requests = requests + 1
				callback({ body = "", header = "HTTP/2 401\r\n" }, "Response code: 401")
			end
		end
		local api = new("PoEAPI"):PoEAPI("token", "refresh-token", os.time() + 3600)
		local requestError
		api:DownloadCharacter("poe2", "TestCharacter", function(_, errMsg)
			requestError = errMsg
		end, true)
		assert.are.equal("Response code: 401", requestError)
		assert.are.equal(2, requests)
		assert.are.equal(1, renewals)
	end)

	it("configures the callback server clipboard fallback for 60 seconds", function()
		local server = assert(io.open("LaunchServer.lua", "r"))
		local source = server:read("*a")
		server:close()

		assert.is_function(assert(loadstring(source, "@LaunchServer.lua")))
		assert.matches("Copy%(url%)", source)
		assert.matches("local stopAt = os%.time%(%) %+ 60", source)
	end)
end)
