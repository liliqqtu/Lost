"use strict";

// Check terrain connectivity only. This is not a movement forecast. Reverse
// BFS needs at most two traversals, even on maps with many deployments.
function analyzeSeizeTerrain({rows, units, objective}, {characters, tiles}) {
  if (objective.victory !== "seize") return null;
  const w=rows[0].length, h=rows.length;
  const index=([x,y])=>y*w+x;
  const cell=i=>[i%w,Math.floor(i/w)];
  const inside=([x,y])=>x>=0 && y>=0 && x<w && y<h;
  if(!inside(objective.cell)) return null;
  const goal=index(objective.cell);
  const board=rows.flat().map(id=>tiles[id]);
  if (!board[goal]?.ground) return null; // existing invalid-objective warning
  const starts=units.filter(u=>u.team==="player" && !u.hidden && inside(u.cell));
  if (!starts.length) return {kind:"empty"};

  function explore(flying) {
    const parent=new Int32Array(board.length).fill(-1);
    const queue=[goal];
    parent[goal]=goal;
    for(let i=0;i<queue.length;i++){
      const at=queue[i];
      const [x,y]=cell(at);
      const neighbors=[];
      if(x>0)neighbors.push(at-1);
      if(x<w-1)neighbors.push(at+1);
      if(y>0)neighbors.push(at-w);
      if(y<h-1)neighbors.push(at+w);
      for(const next of neighbors) {
        if(parent[next]!==-1 || !(board[next].ground || (flying && board[next].air))) continue;
        parent[next]=at;
        queue.push(next);
      }
    }
    return {parent,queue};
  }

  const regions=new Map();
  let best=null;
  for(const unit of starts) {
    const flying=!!characters[unit.character].flies;
    if(!regions.has(flying)) regions.set(flying,explore(flying));
    const {parent}=regions.get(flying);
    const start=index(unit.cell);
    if(parent[start]===-1) continue;
    const conditional=!!unit.requires_recruited;
    // Prefer a guaranteed deployment even if a recruit has a shorter route.
    if(best && !best.conditional && conditional) continue;
    const path=[unit.cell];
    for(let at=start;at!==goal;at=parent[at]) path.push(cell(parent[at]));
    if(!best || (best.conditional && !conditional) || path.length<best.path.length)
      best={kind:"route",unit,path,conditional,flying};
  }
  if(best) return best;
  const region=regions.get(true) || regions.get(false);
  return {kind:"blocked",region:region.queue.map(cell),flying:regions.has(true)};
}

if(typeof module!=="undefined") module.exports=analyzeSeizeTerrain;
