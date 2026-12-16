-- Decisão do Siber (16/12, 23:34; D3 / AUD-014): fatura mensal da comissão emitida à mão no programa de faturação atual, com o
-- resumo mensal do servidor (comissoes_resumo_mensal) como base. A ligação ao InvoiceXpress fica para depois (conta, chave e IVA por decidir).
--  registar_fatura_comissao(empresa, mês, moeda, número): só administradores da ELOLog (papel admin). Só meses já terminados
--  (Europe/Lisbon). Junta os lançamentos ainda sem fatura dessa empresa e moeda até ao fim desse mês (os de meses anteriores que
--  ficaram por faturar, p. ex. com total negativo, entram aqui), exige total > 0, cria a fatura em faturas_plataforma (origem
--  'comissao', periodo = mês, tipo 'fatura', estado 'emitida', número fiscal indicado) e liga-lhe os lançamentos (fatura_id).
--  Uma fatura por empresa, mês e moeda (índice faturas_comissao_mensal_unica). Avisa o administrador e o financeiro da empresa. Auditoria.

create or replace function public.registar_fatura_comissao(p_empresa uuid, p_mes date, p_moeda text, p_numero text) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare v_mes date := date_trunc('month', p_mes)::date; v_moeda text := upper(trim(coalesce(p_moeda, ''))); v_num text := trim(coalesce(p_numero, ''));
        v_total numeric; v_n int; v_fid uuid;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then
    raise exception 'Só os administradores da ELOLog registam faturas de comissão.' using errcode = '42501'; end if;
  if p_empresa is null or v_mes is null or length(v_moeda) <> 3 then raise exception 'Indique a empresa, o mês e a moeda.' using errcode = '22023'; end if;
  if length(v_num) < 3 then raise exception 'Indique o número da fatura emitida no programa de faturação.' using errcode = '22023'; end if;
  if v_mes >= private.mes_lisboa(now()) then
    raise exception 'O mês ainda não terminou: a fatura da comissão regista-se depois do fim do mês.' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtext('fatura_comissao:' || p_empresa::text || ':' || v_moeda));
  if exists (select 1 from faturas_plataforma f where f.empresa_id = p_empresa and f.origem = 'comissao' and f.periodo = v_mes and f.moeda = v_moeda
             and f.tipo = 'fatura' and f.estado <> 'anulada') then
    raise exception 'Já há uma fatura de comissão desta empresa para este mês e moeda.' using errcode = '23505'; end if;
  select coalesce(sum(l.valor), 0), count(*) into v_total, v_n from comissao_lancamentos l
   where l.empresa_id = p_empresa and l.moeda = v_moeda and l.fatura_id is null and l.mes_referencia <= v_mes;
  if v_n = 0 or v_total <= 0 then
    raise exception 'Não há comissão por faturar desta empresa até este mês (total %).', private.valor_pt(v_total) using errcode = '22023'; end if;
  insert into faturas_plataforma (empresa_id, tipo, numero_fiscal, valor, moeda, estado, criado_por, origem, periodo)
    values (p_empresa, 'fatura', v_num, round(v_total, 2), v_moeda, 'emitida', auth.uid(), 'comissao', v_mes) returning id into v_fid;
  update comissao_lancamentos l set fatura_id = v_fid
   where l.empresa_id = p_empresa and l.moeda = v_moeda and l.fatura_id is null and l.mes_referencia <= v_mes;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (p_empresa, auth.uid(), 'plataforma', 'registar_fatura_comissao', 'faturas_plataforma', v_fid::text, null,
            jsonb_build_object('numero', v_num, 'mes', v_mes, 'moeda', v_moeda, 'valor', round(v_total, 2), 'lancamentos', v_n), 'Fatura mensal da comissão');
  insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select f.id, p_empresa, 'fatura_comissao', 'Fatura da comissão ELOLog · ' || to_char(v_mes, 'MM/YYYY'),
         'Fatura ' || v_num || ' de ' || private.valor_pt(round(v_total, 2)) || ' ' || v_moeda || ' (comissão de ' || to_char(v_mes, 'MM/YYYY')
           || '). Veja o extrato em Regras de cobrança › Comissões.', 'faturas_plataforma', v_fid
    from funcionarios f where f.empresa_id = p_empresa and f.ativo and f.papel in ('financeiro', 'admin_empresa');
  return jsonb_build_object('fatura_id', v_fid, 'numero', v_num, 'valor', round(v_total, 2), 'moeda', v_moeda, 'lancamentos', v_n);
end $$;
alter function public.registar_fatura_comissao(uuid, date, text, text) owner to postgres;
revoke all on function public.registar_fatura_comissao(uuid, date, text, text) from public, anon;
grant execute on function public.registar_fatura_comissao(uuid, date, text, text) to authenticated;
