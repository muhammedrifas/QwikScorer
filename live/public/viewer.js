'use strict';
const byId=id=>document.getElementById(id);
const elem=(tag,text)=>{const node=document.createElement(tag);if(text!==undefined)node.textContent=text;return node;};
const rows=value=>Object.values(value||{});
let snapshot={},opened=new Set();
function table(columns,data){
  const div=elem('div'),t=elem('table'),head=t.createTHead().insertRow();
  div.className='scroll';
  for(const [title] of columns)head.append(elem('th',title));
  const body=t.createTBody();
  for(const entry of data){const row=body.insertRow();for(const [,key] of columns)row.insertCell().textContent=entry[key]??'—';}
  div.append(t);return div;
}
function disclosure(id,label){
  const d=elem('details');d.open=opened.has(id);d.append(elem('summary',label));
  d.addEventListener('toggle',()=>{if(d.isConnected){if(d.open)opened.add(id);else opened.delete(id);}});
  return d;
}
function matchSummary(card,innings,count){
  const box=elem('div');
  box.className='match-summary';
  const phase=card.phase || (card.status==='In play'?'live':count===2?'final':'break');
  const top=elem('div');
  top.className='fixture-line';
  const title=elem('div');
  if(card.matchNumber)title.append(elem('small','Match '+card.matchNumber));
  title.append(elem('h2',card.title));
  const badge=elem('span',phase==='live'?'Live':phase==='break'?'Innings break':'Final');
  badge.className='phase '+phase;
  top.append(title,badge);
  const line=elem('div');
  line.className='score-line';
  line.append(elem('strong',innings.score),elem('span',innings.team));
  let situation=innings.overs+' / '+card.overs+' overs';
  if(phase==='final')situation=card.status;
  else if(phase==='live' && card.target && Number.isInteger(innings.legalBalls)){
    situation+=' · Need '+(card.target-innings.runs)+' from '+(6*card.overs-innings.legalBalls)+' balls';
  }else if(card.target)situation+=' · Target '+card.target;
  else if(phase==='break')situation+=' · '+card.status;
  box.append(top,line,elem('p',situation));
  if(phase==='live'){
    const pair=elem('div');pair.className='crease-pair';
    for(const [label,name] of [['Batting',innings.striker],['Bowling',innings.bowler]]){
      const player=elem('div');player.append(elem('small',label),elem('span',name));pair.append(player);
    }
    box.append(pair);
    const marks=rows(innings.over);
    if(marks.length){
      const over=elem('div');over.className='over-strip';over.append(elem('small','Recent over'));
      for(const mark of marks)over.append(elem('span',mark==='0'?'•':mark));
      box.append(over);
    }
  }
  return box;
}
function render(){
  const root=snapshot||{},list=byId('matches'),stats=byId('stats');
  byId('title').textContent=root.title||'Scoreboard unavailable';
  list.replaceChildren();stats.replaceChildren();
  for(const id of rows(root.order)){
    const card=root[id];if(!card)continue;
    const innings=rows(card.innings),s=innings.at(-1);if(!s)continue;
    const a=elem('article');
    a.append(matchSummary(card,s,innings.length));
    const d=disclosure(id,'Full scorecard');
    for(const inn of innings){
      d.append(elem('h3',inn.team+'  '+inn.score+' ('+inn.overs+' ov)'),elem('p','Extras '+inn.extras),
        table([['Batter','name'],['Dismissal','out'],['R','runs'],['B','balls'],['4s','fours'],['6s','sixes'],['SR','sr']],rows(inn.bat)),
        table([['Bowler','name'],['O','overs'],['R','runs'],['W','wickets'],['Econ','econ']],rows(inn.bowl)));
    }
    a.append(d);list.append(a);
  }
  if(!root.title){list.append(elem('p','Ask the scorer to check the link and publishing status.'));return;}
  if(!rows(root.order).length)list.append(elem('p','No published matches.'));
  const data=rows(root.stats);
  if(data.length){
    stats.append(elem('h2','Player stats'));
    for(const bat of [true,false]){
      const d=disclosure(bat?'batStats':'bowlStats',bat?'Batting':'Bowling');
      const fields=bat?[['Player','name'],['Inns','innings'],['Runs','runs'],['Balls','balls'],['HS','high'],['SR','sr']]:
        [['Player','name'],['Overs','overs'],['Runs','conceded'],['Wkts','wickets'],['Econ','econ']];
      d.append(table(fields,[...data].sort((a,b)=>bat?b.runs-a.runs:b.wickets-a.wickets)));stats.append(d);
    }
  }
}
function assign(path,value){
  const keys=path.split('/').filter(Boolean);
  if(!keys.length){snapshot=value||{};return;}
  let parent=snapshot;
  for(const key of keys.slice(0,-1)){parent[key]??={};parent=parent[key];}
  if(value===null)delete parent[keys.at(-1)];else parent[keys.at(-1)]=value;
}
async function connect(){
  const match=/^#([a-zA-Z0-9_-]{1,128})\/([0-9a-f]{32})$/.exec(location.hash);
  if(!match){byId('status').textContent='Open a link from the scorer';return;}
  const response=await fetch('/__/firebase/init.json');if(!response.ok)throw Error('Firebase Hosting setup required');
  const config=await response.json();
  const db=new URL(config.databaseURL);
  if(db.protocol!=='https:')throw Error('Firebase database setup required');
  const stream=new EventSource(new URL('/live/'+match[1]+'/'+match[2]+'.json',db));
  for(const kind of ['put','patch'])stream.addEventListener(kind,e=>{
    const update=JSON.parse(e.data);
    if(kind==='put')assign(update.path,update.data);
    else for(const [key,val] of Object.entries(update.data||{}))assign(update.path+'/'+key,val);
    byId('status').textContent='Connected · '+new Date().toLocaleTimeString();render();
  });
  stream.onerror=()=>{byId('status').textContent='Reconnecting · showing last received score';};
  stream.addEventListener('cancel',()=>{stream.close();byId('status').textContent='Access unavailable';});
}
connect().catch(()=>{byId('status').textContent='Unable to connect. Check Firebase setup and reload.';});
