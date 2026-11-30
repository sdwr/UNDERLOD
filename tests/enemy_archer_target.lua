-- Run: luajit tests/enemy_archer_target.lua
local function noop() end
Helper={Unit={teams={}}}
dofile('helper/helper_target.lua')
math.clamp=function(x,a,b) return math.max(a,math.min(b,x)) end
local color={clone=function(self) return self end}
green={[0]=color,[3]=color}; red={[0]=color}; blue={[0]=color}
Set_Enemy_Shape=noop
Circle=function() return {} end
attack_ranges={['big-archer']=100,ranged=100}
gw,gh=480,270
main={current={main={}}}
enemy_to_class={}
for _,kind in ipairs({'small_archer','archer','big_goblin_archer','goblin_archer'}) do
  dofile('enemies/regular/'..kind..'.lua')
  local archer={x=0,y=0}
  enemy_to_class[kind].init_enemy(archer)
  local far={x=80,y=0}; local close={x=30,y=0}
  local dead={x=1,y=0,dead=true}; local hidden={x=2,y=0,untargetable=true}
  Helper.Unit.teams={{troops={far,dead}},{troops={hidden,close}}}
  local shot=archer.attack_options[1]
  assert(shot.viable()==close)
  shot.oncast(); assert(archer.target==close)
  far.x=10; shot.oncast(); assert(archer.target==far)
  far.dead=true; shot.oncast(); assert(archer.target==close)
  close.x=200
  assert((shot.viable()==close)==(kind=='goblin_archer'))
  close.dead=true; assert(not shot.viable())
  shot.oncast(); assert(not archer.target)
end
print('enemy archers: nearest troop per shot, team changes, dead/untargetable filtering, range, and empty field passed')