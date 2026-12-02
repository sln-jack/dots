local csharp = {}

-- Loaded projects by client id
csharp.loaded = {}

-- Find the nearest .csproj at or above dir
function csharp.project(dir)
  return vim.fs.find(function(name) return name:match('%.csproj$') end, { path = dir, upward = true })[1]
end

-- Find a project and all its references recursively
function csharp.project_closure(project, seen)
  seen = seen or {}
  if seen[project] then return seen end
  seen[project] = true

  local file = io.open(project)
  local xml = file:read('*a'):gsub('<!%-%-.-%-%->', '')
  file:close()

  local dir = vim.fs.dirname(project)
  for include in xml:gmatch('<ProjectReference%s+Include="([^"]+)"') do
    local pattern = dir .. '/' .. include:gsub('\\', '/')
    for _, ref in ipairs(vim.fn.glob(pattern, false, true)) do
      csharp.project_closure(vim.fs.normalize(ref), seen)
    end
  end
  return seen
end

-- Open a project in the server
function csharp.open(client, project)
  client:notify('project/open', {projects = { vim.uri_from_fname(project) }})
  csharp.loaded[client.id] = vim.tbl_extend('keep', csharp.loaded[client.id] or {}, csharp.project_closure(project))
end

-- Reuse the server if it has any related project loaded
function csharp.join(client, project)
  local loaded = csharp.loaded[client.id]
  if not loaded then return false end
  if loaded[project] then return true end

  for related in pairs(csharp.project_closure(project)) do
    if loaded[related] then
      csharp.open(client, project)
      return true
    end
  end
  return false
end

return csharp
