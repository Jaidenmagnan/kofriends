local Blitbuffer = require("ffi/blitbuffer")
local ImageWidget = require("ui/widget/imagewidget")
local RenderImage = require("ui/renderimage")
local mime = require("mime")

local Cover = { width = 48, height = 72 }

function Cover.encode(document)
    local original = document:getCoverPageImage()
    if not original then return end
    local factor = math.min(Cover.width / original:getWidth(), Cover.height / original:getHeight())
    local width = math.max(1, math.floor(original:getWidth() * factor))
    local height = math.max(1, math.floor(original:getHeight() * factor))
    local cover = RenderImage:scaleBlitBuffer(original, width, height, true)
    local left = math.floor((Cover.width - width) / 2)
    local top = math.floor((Cover.height - height) / 2)
    local rows = {}
    local blank = ("\255"):rep(Cover.width)
    for y = 0, Cover.height - 1 do
        if y >= top and y < top + height then
            local pixels = {}
            for x = 0, width - 1 do
                pixels[#pixels + 1] = string.char(cover:getPixel(x, y - top):getColor8().a)
            end
            rows[#rows + 1] = blank:sub(1, left) .. table.concat(pixels) .. blank:sub(left + width + 1)
        else
            rows[#rows + 1] = blank
        end
    end
    cover:free()
    return (mime.b64(table.concat(rows)))
end

function Cover.widget(encoded, width, height)
    if type(encoded) ~= "string" or #encoded ~= 4608 then return end
    local bytes = mime.unb64(encoded)
    if not bytes or #bytes ~= Cover.width * Cover.height then return end
    local image = Blitbuffer.new(Cover.width, Cover.height, Blitbuffer.TYPE_BB8)
    for y = 0, Cover.height - 1 do
        for x = 0, Cover.width - 1 do
            image:setPixel(x, y, Blitbuffer.Color8(bytes:byte(y * Cover.width + x + 1)))
        end
    end
    return ImageWidget:new{ image = image, image_disposable = false, width = width, height = height }
end

return Cover
