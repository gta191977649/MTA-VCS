-- MTA validates the cached checksum for each downloadFile request. Shared cast
-- members can be used by later movies without transferring their files again.
local transfer

function CancelMovieDownload()
    transfer = nil
end

function RequestMovieAssets(entry, finished)
    local file = fileOpen(entry.data, true)
    if not file then return false, "Cannot read "..entry.data end
    local scene = fromJSON(fileRead(file, fileGetSize(file)))
    fileClose(file)
    if not scene or type(scene.models) ~= "table" then return false, "Invalid cast in "..entry.data end
    local bank = "actors/motion/"..entry.name:lower()
    local paths = {[entry.audio]=true, [bank..".ifp"]=true, [bank..".bin"]=true}
    for _, actor in ipairs(scene.models) do
        local base = "actors/model/"..actor.model:lower()
        paths[base..".dff"], paths[base..".txd"], paths[base..".json"] = true, true, true
    end
    local request = {pending={}, count=0, finished=finished}
    for path in pairs(paths) do request.pending[path] = true; request.count = request.count + 1 end
    transfer = request
    for path in pairs(paths) do
        if not downloadFile(path) then
            transfer = nil
            return false, "Cannot request "..path
        end
    end
    return true
end

addEventHandler("onClientFileDownloadComplete", resourceRoot, function(path, success)
    local request = transfer
    if not request or not request.pending[path] then return end
    if not success then
        transfer = nil
        request.finished(false, "Transfer failed for "..path)
        return
    end
    request.pending[path] = nil
    request.count = request.count - 1
    if request.count == 0 then
        transfer = nil
        request.finished(true)
    end
end, false)
