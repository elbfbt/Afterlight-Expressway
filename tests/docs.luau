-- Asserts the README's test inventory matches the tests that actually exist.
-- A test added without a doc update fails here instead of drifting silently.
local fs=require('@lune/fs')
local WORDS={two=2,three=3,four=4,five=5,six=6,seven=7,eight=8,nine=9,ten=10,eleven=11,twelve=12,thirteen=13,fourteen=14,fifteen=15,sixteen=16,seventeen=17,eighteen=18,nineteen=19,twenty=20}
-- Every test file on disk, without the extension.
local actual={}
for _,name in ipairs(fs.readDir('tests')) do
    local base=name:match('^(.*)%.luau$')
    if base then table.insert(actual,base) end
end
table.sort(actual)
assert(#actual>0,'no test files found under tests/')
-- The single README sentence that enumerates them.
local sentence
for line in fs.readFile('README.md'):gmatch('[^\n]+') do
    if line:find('tests are',1,true) and line:find('`',1,true) then sentence=line break end
end
assert(sentence,'README no longer enumerates the tests; restore the "The <n> tests are ..." sentence')
-- The spelled-out count must agree with the list it introduces.
local word=sentence:match('The (%a+) tests are')
assert(word and WORDS[word],('README test sentence lost its spelled-out count (got %q)'):format(tostring(word)))
local documented={}
for name in sentence:gmatch('`([^`]+)`') do documented[name]=true end
local documentedCount=0
for _ in pairs(documented) do documentedCount+=1 end
assert(WORDS[word]==documentedCount,('README says %q (%d) but lists %d: %s'):format(word,WORDS[word],documentedCount,sentence))
-- The documented set and the on-disk set must be identical, in both directions.
for _,name in ipairs(actual) do
    assert(documented[name],('tests/%s.luau exists but the README does not list it'):format(name))
end
for name in pairs(documented) do
    assert(fs.isFile('tests/'..name..'.luau'),('README lists %q but tests/%s.luau does not exist'):format(name,name))
end
print(('PASS: README documents all %d tests and invents none'):format(#actual))
