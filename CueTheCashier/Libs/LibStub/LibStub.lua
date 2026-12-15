-- LibStub: a tiny versioning stub for shared libraries. Every addon that
-- carries a library carries this file too; the newest copy wins.
-- LibStub is in the public domain (WoWAce community). This copy follows its
-- well-known interface: LibStub:NewLibrary, LibStub:GetLibrary, LibStub(name).
local MAJOR, MINOR = "LibStub", 2
local LibStub = _G[MAJOR]

if not LibStub or LibStub.minor < MINOR then
  LibStub = LibStub or { libs = {}, minors = {} }
  _G[MAJOR] = LibStub
  LibStub.minor = MINOR

  -- Returns the library table to fill in, or nil when an equal or newer
  -- copy is already loaded.
  function LibStub:NewLibrary(major, minor)
    assert(type(major) == "string", "Bad argument #2 to `NewLibrary' (string expected)")
    minor = assert(tonumber(string.match(tostring(minor), "%d+")), "Minor version must either be a number or contain a number.")
    local oldminor = self.minors[major]
    if oldminor and oldminor >= minor then return nil end
    self.minors[major], self.libs[major] = minor, self.libs[major] or {}
    return self.libs[major], oldminor
  end

  function LibStub:GetLibrary(major, silent)
    if not self.libs[major] and not silent then
      error(("Cannot find a library instance of %q."):format(tostring(major)), 2)
    end
    return self.libs[major], self.minors[major]
  end

  function LibStub:IterateLibraries() return pairs(self.libs) end

  setmetatable(LibStub, { __call = LibStub.GetLibrary })
end
