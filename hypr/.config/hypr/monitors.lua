local laptop = {
    output = "eDP-1",
    mode = "preferred",
    position = "auto",
    scale = "auto",
    disabled = false,
}

hl.monitor(laptop)

-- Main monitor
hl.monitor({
    output = "DP-2",
    mode = "2560x1440@120",
    position = "auto",
    scale = 1.25,
})

-- Fallback for other monitors
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = 1,
})


-- LID MANAGEMENT

local lid_closed = false
local timer

local function read_lid_state()
    local file = io.popen("cat /proc/acpi/button/lid/*/state 2>/dev/null")
    if not file then return end

    local state = file:read("*a")
    file:close()

    if state:find("closed") then
        lid_closed = true
    elseif state:find("open") then
        lid_closed = false
    end
end

local function get_external_monitor()
    for _, monitor in ipairs(hl.get_monitors()) do
        if monitor.name ~= laptop.output
            and monitor.name ~= "FALLBACK"
            and not monitor.name:match("^HEADLESS") then
            return monitor.name
        end
    end
end

local function update_monitors(allow_suspend)
    local external = get_external_monitor()
    local disable = lid_closed and external ~= nil

    if laptop.disabled ~= disable then
        if disable then
            hl.dispatch(hl.dsp.focus({ monitor = external }))
        end

        laptop.disabled = disable
        hl.monitor(laptop)
    end

    if lid_closed and not external and allow_suspend then
        hl.dispatch(hl.dsp.exec_cmd("systemctl suspend"))
    end
end

local function schedule_update(allow_suspend)
    if timer then
        timer:set_enabled(false)
    end

    timer = hl.timer(function()
        timer = nil
        update_monitors(allow_suspend)
    end, {
        timeout = 300,
        type = "oneshot",
    })
end


-- Lid events

hl.bind("switch:on:Lid Switch", function()
    lid_closed = true
    schedule_update(true)
end, { locked = true })

hl.bind("switch:off:Lid Switch", function()
    lid_closed = false
    schedule_update(false)
end, { locked = true })


-- Monitor events

hl.on("monitor.added", function(monitor)
    if monitor.name ~= laptop.output and lid_closed then
        schedule_update(false)
    end
end)

hl.on("monitor.removed", function(monitor)
    if monitor.name ~= laptop.output and lid_closed then
        schedule_update(true)
    end
end)


-- Startup and reload

local function sync()
    read_lid_state()
    schedule_update(false)
end

hl.on("hyprland.start", sync)
hl.on("config.reloaded", sync)

-- PRESENTATION MODE

hl.bind("SUPER + P", function()
    local external = get_external_monitor()

    if not external or lid_closed then return end

    hl.monitor({
        output = external,
        mode = "preferred",
        position = "auto",
        scale = 1,
        mirror = laptop.output,
    })
end)

hl.bind("SUPER + SHIFT + P", function()
    hl.dispatch(hl.dsp.exec_cmd("hyprctl reload"))
end)
