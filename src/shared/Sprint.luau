--!strict
local Road=require(script.Parent.Road)
local Sprint={}
export type Run={mode:string,serial:number,elapsed:number,best:number,progress:number,next:number,penalty:number,started:number,reason:string}
function Sprint.new(best:number,serial:number):Run
  return {mode='free',serial=serial,elapsed=0,best=best,progress=Road.START,next=1,penalty=0,started=0,reason=''}
end
function Sprint.go(r:Run,now:number)
  r.mode,r.started,r.progress,r.next,r.elapsed,r.penalty,r.reason='sprint',now,Road.START,1,0,0,''
end
function Sprint.update(r:Run,now:number,increment:number,onRoad:boolean):boolean
    if r.mode~='sprint' then return false end
    r.elapsed=math.max(0,now-r.started)+r.penalty
    if not onRoad or math.abs(increment)>125 then return false end
    local previous=r.progress
    r.progress+=increment
    local target=Road.CHECKPOINTS[r.next] or Road.FINISH
    if increment>0 and previous<target and r.progress>=target then
        if r.next>#Road.CHECKPOINTS then
            r.mode='finish'
            if r.best==0 or r.elapsed<r.best then r.best=r.elapsed; r.reason='New personal best' else r.reason='Run complete' end
        else r.next+=1 end
        return true
    end
    return false
end
return Sprint
