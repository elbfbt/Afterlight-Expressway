-- Public-domain audio from Roblox's own Creator Store library, not uploads: every id below
-- is a free SoundEffect marked public domain, so any experience may play it. Checked against
-- the asset APIs: each one resolves as audio (asset type 3) and none is permission-restricted
-- (the private uploads returned 403 "user is not authorized"; these return only the 401 that
-- an authenticated client satisfies). A 0 means "use the sound that ships inside the client".
-- Any of these can be overridden by a numeric attribute of the same name on ReplicatedStorage.Afterlight.
return {
    EngineLow=136879383138011,  -- Truck Engine Idle 02, 3s loop
    EngineHigh=98076378627817,  -- Car engine sound, 8s loop
    Wind=687874741,             -- Wind Loop, 4s
    Tyre=8763693960,            -- Car Tire Screeching, 2s
    Bump=8125594257,            -- Car Crash Sound, 1s
    Gate=0,                     -- built-in ping, no third-party id needed
    Traffic=100577176541951,    -- Looped Diesel Engine Rev at 800 RPM, 5s
}
