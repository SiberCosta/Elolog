/* Elolog — cliente: encomendas e pedidos sempre atualizados a partir do servidor (v70).
   A cada 30 s (e ao voltar à página) lê as simulações enviadas e as encomendas do cliente (o RLS só devolve as dele),
   junta-as às «operações» que os ecrãs do cliente já usam e redesenha. Quando um estado muda, mostra um aviso.
   Sem servidor (modo de demonstração) não faz nada. */
(function(){const S=()=>window.ELOLogServidor;
  const ETAPA={aprovacao:"Aprovação",agendamento:"Recolha",recolha:"Recolha",armazenamento:"Armazenamento",expedicao:"Expedição",em_transito:"Em trânsito",destino:"Destino",disponivel:"Disponível",levantada:"Levantado",entregue:"Levantado",cancelada:"Cancelada"};/* v215: «disponivel» aparecia em bruto */
  const NOME={aprovacao:"em aprovação pelo prestador",agendamento:"recolha agendada",recolha:"em recolha",armazenamento:"no armazém",expedicao:"em expedição",em_transito:"em trânsito",destino:"chegou ao destino",disponivel:"disponível para levantar",levantada:"levantada",entregue:"entregue",cancelada:"cancelada"};
  const eur=(v,m)=>v==null?"Por cotação":window.elologMoeda.fmt(v,m);
  let assinatura="",estados=null,ocupado=false,temporizador=null;
  const ativo=()=>currentUser?.role==="cliente"&&currentUser?.authenticatedBy!=="local-demo"&&!!S()?.ativo?.();

  let historico={};
  function juntar(sims,encs){const porSim={};encs.forEach(e=>{if(e.simulacao_id)porSim[e.simulacao_id]=e});
    const linhas=[...encs.map(e=>({codigo:e.codigo,antigo:sims.find(x=>x.id===e.simulacao_id)?.codigo,origem:e.origem,destino:e.destino,carga:e.tipo_carga,peso:e.peso_kg,volume:e.volume_m3,data:e.data_prevista,
        total:eur(e.preco_total,e.moeda),moeda:e.moeda,uid:e.id,atualizada:e.updated_at,etapa:ETAPA[e.estado]||e.estado,status:e.estado==="cancelada"?"Cancelada":e.suspensa?"Suspensa":ETAPA[e.estado]||e.estado,criado:e.created_at,estado:e.estado,suspensa:!!e.suspensa,chegada:e.chegada_prevista||null,partida:e.partida_prevista||null,navio:e.navio||""})),
      ...sims.filter(x=>!porSim[x.id]&&!["rascunho","convertida"].includes(x.estado)).map(x=>({codigo:x.codigo,origem:x.origem,destino:x.destino,carga:x.tipo_carga,peso:x.peso_kg,volume:x.volume_m3,data:x.data_prevista,
        total:x.preco_estimado==null?"Por cotação":eur(x.preco_estimado,x.moeda_estimada),moeda:x.moeda_estimada,etapa:"Cotação",status:x.estado==="cancelada"?"Cancelada":"Cotação",criado:x.created_at,estado:"sim_"+x.estado}))];
    linhas.forEach(l=>{let o=operations.find(x=>x.id===l.codigo)||(l.antigo&&operations.find(x=>x.id===l.antigo));
      if(!o){o={id:l.codigo,client:currentUser.name,createdAt:l.criado};operations.unshift(o)}
      Object.assign(o,{id:l.codigo,client:o.client||currentUser.name,origin:l.origem,destination:l.destino,cargo:o.cargo||l.carga||"",weight:l.peso!=null?`${Number(l.peso)} kg`:o.weight,
        volume:l.volume!=null?Number(l.volume):o.volume,date:l.data||o.date,total:l.total,currency:window.elologMoeda.norm(l.moeda),stage:l.etapa,status:l.status,suspended:!!l.suspensa,estadoServidor:l.estado,uidServidor:l.uid,servidor:true,updatedAt:l.atualizada||o.updatedAt,arrivalDate:l.chegada||null,departureDate:l.partida||null,vessel:l.navio||""});
      /* v112: a última mudança de etapa registada no servidor (quem, quando, de onde para onde) alimenta o Fluxo Vivo */
      /* v155: a simulação aceite passa a ser esta encomenda: sai o registo antigo, fica o número anterior */
      if(l.antigo){o.simulationId=l.antigo;for(let i=operations.length-1;i>=0;i--){if(operations[i]!==o&&String(operations[i].id)===l.antigo)operations.splice(i,1)}
        if(typeof payments!=="undefined"&&Array.isArray(payments))payments.forEach(p=>{if(String(p.operationId)===l.antigo)p.operationId=o.id})}
      const h=l.uid&&historico[l.uid];if(h)o.lastStatusChange={datetime:h.created_at,employee:h.responsavel||"",previous:ETAPA[h.de]||h.de,next:ETAPA[h.para]||h.para,note:h.nota||""}});
    return linhas}

  /* v-limpar (17/12): encomendas e pagamentos que vieram do servidor e já lá não existem (ex.: apagados na limpeza de 16/12)
     saem do navegador; antes ficavam para sempre, com um «pagamento por fazer» que não existia. Só com as listas completas. */
  function limpar(sims,encs){if(sims.length>=100||encs.length>=200)return;
    const vivos=new Set([...sims.map(x=>x.codigo),...encs.map(x=>x.codigo)]),saiu=new Set(),meu=o=>!o.client||o.client===currentUser.name;
    for(let i=operations.length-1;i>=0;i--){const o=operations[i];if(o?.servidor===true&&meu(o)&&!vivos.has(String(o.id))){saiu.add(String(o.id));operations.splice(i,1)}}
    if(saiu.size&&typeof payments!=="undefined"&&Array.isArray(payments))for(let i=payments.length-1;i>=0;i--)if(payments[i]?.servidor===true&&saiu.has(String(payments[i].operationId)))payments.splice(i,1);
    return saiu.size}

  function avisar(linhas){const agora={};linhas.forEach(l=>agora[l.codigo]=l.estado);
    if(estados)linhas.forEach(l=>{const antes=estados[l.codigo];if(antes&&antes!==l.estado&&NOME[l.estado])showPlatformNotice?.(`Encomenda ${l.codigo}: ${NOME[l.estado]}.`,"success");
      else if(!antes&&l.antigo&&estados[l.antigo])showPlatformNotice?.(`O prestador aceitou o seu pedido: encomenda ${l.codigo} criada.`,"success")});
    estados=agora}

  function redesenhar(){window.elologSemSaltos?.proteger();try{renderClientTracking?.()}catch(e){}try{renderClientDashboard?.()}catch(e){}}

  async function atualizar(forcar){if(ocupado||!ativo())return;ocupado=true;
    try{const c=await S().cliente(),{data:u}=await c.auth.getUser();if(!u?.user)return;
      const [s,e]=await Promise.all([c.from("simulacoes").select("id,codigo,origem,destino,tipo_carga,peso_kg,volume_m3,estado,preco_estimado,moeda_estimada,data_prevista,created_at,updated_at").eq("cliente_id",u.user.id).order("created_at",{ascending:false}).limit(100),
        c.from("encomendas").select("id,codigo,simulacao_id,origem,destino,tipo_carga,peso_kg,volume_m3,estado,suspensa,preco_total,moeda,data_prevista,chegada_prevista,partida_prevista,navio,created_at,updated_at").eq("cliente_id",u.user.id).order("created_at",{ascending:false}).limit(200)]);
      if(s.error||e.error)throw s.error||e.error;
      historico={};const ids=e.data.map(x=>x.id);if(ids.length){const{data:hs}=await c.rpc("historico_cliente",{p_encomendas:ids});/* AUD-025: o cliente lê o histórico pela função, sem campos internos */
        (hs||[]).forEach(x=>{if(!historico[x.encomenda_id])historico[x.encomenda_id]=x})}
      const nova=JSON.stringify([s.data.map(x=>[x.codigo,x.estado,x.updated_at]),e.data.map(x=>[x.codigo,x.estado,x.updated_at])]);
      if(!forcar&&nova===assinatura)return;assinatura=nova;const linhas=juntar(s.data,e.data);limpar(s.data,e.data);avisar(linhas);try{saveAll?.()}catch(_){}redesenhar()}
    catch(err){console.warn("Elolog: atualização das encomendas falhou.",err?.message||err)}finally{ocupado=false}}

  function iniciar(){clearInterval(temporizador);if(!ativo())return;atualizar(true);temporizador=setInterval(()=>{if(document.visibilityState==="visible"&&!window.elologSinc?.ativo?.())atualizar(false)},3e4)}/* v221: com o motor de sincronização ligado, as encomendas chegam pelo Realtime ou pelo polling incremental */
  document.addEventListener("visibilitychange",()=>{if(document.visibilityState==="visible")atualizar(false)});
  if(typeof startApp==="function"){const ini=startApp;startApp=async function(){const r=await ini.apply(this,arguments);iniciar();return r}}
  window.elologAtualizarCliente=()=>atualizar(true);
})();
