-- Jellyfin/Emby source plugin for the Aqloss media server screen.
--
-- Aqloss calls source_ping, source_albums and source_tracks with the instance
-- configuration: { url, username, password, name, ... }.

local token = nil
local token_key = nil

local function base(cfg)
  return (cfg.url or ''):gsub('/+$', '')
end

local function auth(cfg)
  local key = base(cfg) .. '|' .. (cfg.username or '')
  if token ~= nil and token_key == key then
    return token
  end
  local body = aqloss.json_encode({
    Username = cfg.username or '',
    Pw = cfg.password or '',
  })
  local raw = aqloss.http_post(base(cfg) .. '/Users/AuthenticateByName', {
    ['Content-Type'] = 'application/json',
    ['Authorization'] = 'MediaBrowser Client="Aqloss", Device="Desktop", '
      .. 'DeviceId="aqloss-lua", Version="1.0"',
  }, body)
  if not raw then
    return nil
  end
  local data = aqloss.json_decode(raw)
  token = data and data.AccessToken
  token_key = key
  return token
end

local function get_json(url)
  local raw = aqloss.http_get(url)
  if not raw then
    return nil
  end
  return aqloss.json_decode(raw)
end

local function cover(cfg, item_id, key)
  if not item_id or item_id == '' then
    return nil
  end
  return base(cfg) .. '/Items/' .. item_id
    .. '/Images/Primary?maxHeight=300&api_key=' .. tostring(key)
end

function source_ping(cfg)
  local key = auth(cfg)
  if not key then
    return false
  end
  return get_json(base(cfg) .. '/System/Info?api_key=' .. key) ~= nil
end

function source_albums(cfg)
  local key = auth(cfg)
  if not key then
    return {}
  end
  local limit = tonumber(cfg.limit) or 300
  local data = get_json(
    base(cfg) .. '/Items?IncludeItemTypes=MusicAlbum&Recursive=true'
      .. '&SortBy=SortName&Limit=' .. tostring(limit)
      .. '&api_key=' .. key
  )
  local out = {}
  for _, item in ipairs(data and data.Items or {}) do
    out[#out + 1] = {
      id = item.Id,
      name = item.Name or '',
      artist = item.AlbumArtist or '',
      trackCount = item.ChildCount or 0,
      coverUrl = cover(cfg, item.Id, key),
    }
  end
  return out
end

function source_tracks(cfg)
  local key = auth(cfg)
  if not key then
    return {}
  end
  local data = get_json(
    base(cfg) .. '/Items?ParentId=' .. tostring(cfg.albumId)
      .. '&IncludeItemTypes=Audio&Recursive=true'
      .. '&SortBy=ParentIndexNumber,IndexNumber&api_key=' .. key
  )
  local out = {}
  for _, item in ipairs(data and data.Items or {}) do
    local ticks = item.RunTimeTicks or 0
    local artist = item.Artist
    if not artist and item.Artists and item.Artists[1] then
      artist = item.Artists[1]
    end
    out[#out + 1] = {
      id = item.Id,
      title = item.Name or '',
      artist = artist or '',
      album = item.Album or '',
      albumId = item.AlbumId or cfg.albumId,
      trackNumber = item.IndexNumber or 0,
      durationSecs = ticks / 10000000,
      streamUrl = base(cfg) .. '/Audio/' .. item.Id
        .. '/stream?static=true&api_key=' .. key,
      coverUrl = cover(cfg, item.AlbumId or cfg.albumId, key),
    }
  end
  return out
end
