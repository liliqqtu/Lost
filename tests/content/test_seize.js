"use strict";
const test=require("node:test");
const assert=require("node:assert/strict");
const analyze=require("../../tools/creator/web/seize.js");

const source={
  tiles:{".":{ground:true},"~":{air:true},"#":{}},
  characters:{rider:{flies:true},scout:{flies:false}}
};
const player=(x,y,extra={})=>({cell:[x,y],team:"player",character:"scout",...extra});
const route=(rows,cell,units)=>analyze({
  rows:rows.map(row=>Array.from(row)),objective:{victory:"seize",cell},units
},source);

test("routes follow orthogonal squares and ignore enemy occupation",()=>{
  const result=route([".#.","..."],[2,0],[player(0,0),player(2,0,{team:"enemy"})]);
  assert.deepEqual(result.path,[[0,0],[0,1],[1,1],[2,1],[2,0]]);
  assert.deepEqual(route(["."],[0,0],[player(0,0)]).path,[[0,0]]);
});

test("diagonals, row edges and isolated objectives do not connect",()=>{
  const result=route(["#.",".#"],[1,0],[player(0,1)]);
  assert.equal(result.kind,"blocked");
  assert.deepEqual(result.region,[[1,0]]);
  assert.equal(route([".#."],[2,0],[player(0,0,{character:"rider"})]).kind,"blocked");
});

test("flyers can cross water, hidden and non-player units do not count",()=>{
  const ground=player(0,0), flyer=player(0,0,{character:"rider"});
  assert.equal(route([".~."],[2,0],[ground]).kind,"blocked");
  assert.equal(route([".~."],[2,0],[flyer]).flying,true);
  assert.equal(route([".~."],[2,0],[{...flyer,hidden:true},{...flyer,team:"ally"}]).kind,"empty");
});

test("prefer guaranteed deployments to a closer possible recruit",()=>{
  const recruit=player(1,0,{requires_recruited:true}), start=player(0,0);
  for (const units of [[recruit,start],[start,recruit]]) {
    const result=route(["..."],[2,0],units);
    assert.equal(result.unit,start);
    assert.equal(result.conditional,false);
  }
  assert.equal(route([".#.."],[3,0],[start,player(2,0,{requires_recruited:true})]).conditional,true);
});

test("ignore non-seize, off-map and unwalkable targets",()=>{
  assert.equal(analyze({objective:{victory:"survive"}},source),null);
  assert.equal(route([".#"],[1,0],[player(0,0)]),null);
  assert.equal(route(["..",".."],[2,0],[player(0,0)]),null);
});

test("maximum board, no input mutation",()=>{
  const rows=Array(100).fill(".".repeat(100));
  const start=Object.freeze(player(99,99));
  assert.equal(route(rows,[0,0],[start]).path.length,199);
});
