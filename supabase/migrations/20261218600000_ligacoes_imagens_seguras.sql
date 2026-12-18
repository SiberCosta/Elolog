-- N-05 (análise de 18/12/2026): ligações e imagens do site público só para destinos seguros.
--  1. site_publicacoes.ligacao: o padrão antigo aceitava qualquer texto começado por «/», incluindo «//outro-site.com» (endereço relativo
--     ao protocolo, que o navegador abre noutro domínio) e «/\outro-site.com» (alguns navegadores tratam «\» como «/»). Passa a exigir
--     que, depois da primeira «/», não venha outra «/» nem «\».
--  2. site_publicacoes.imagem e prestador_classificacao.logo: aceitavam qualquer projeto *.supabase.co. Passam a aceitar só o
--     armazenamento «site-publico» do projeto da ELOLog (wcggcpdiswbzrdpwgdpb), sem «..» no caminho.
--     Num projeto Supabase novo, trocar «wcggcpdiswbzrdpwgdpb» nestas duas regras (ver documentacao/PRODUCAO.md).
-- NOT VALID: as regras valem para tudo o que se escrever daqui em diante; as linhas que já existem não são reverificadas, para a
-- migração não falhar na produção por causa de um valor antigo. Para as verificar depois:
--   alter table public.site_publicacoes validate constraint site_publicacoes_ligacao_check; (idem para as outras duas)
-- O site e a consola aplicam as mesmas regras no navegador (site/scripts/site-conteudo.js, app/comum/atualizacoes-plataforma.js,
-- app/administracao/site-publicacoes.js).

alter table public.site_publicacoes drop constraint site_publicacoes_ligacao_check;
alter table public.site_publicacoes add constraint site_publicacoes_ligacao_check
  check (ligacao is null or ligacao ~ '^(https://(www\.)?elolog\.pt(/|$)|/([^/\\]|$)|#|\.\./)') not valid;

alter table public.site_publicacoes drop constraint site_publicacoes_imagem_check;
alter table public.site_publicacoes add constraint site_publicacoes_imagem_check
  check (imagem is null or (imagem ~ '^https://wcggcpdiswbzrdpwgdpb\.supabase\.co/storage/v1/object/public/site-publico/publicacoes/[A-Za-z0-9._-]+$'
         and imagem !~ '\.\.')) not valid;

alter table public.prestador_classificacao drop constraint prestador_classificacao_logo_check;
alter table public.prestador_classificacao add constraint prestador_classificacao_logo_check
  check (logo is null or (logo ~ '^https://wcggcpdiswbzrdpwgdpb\.supabase\.co/storage/v1/object/public/site-publico/[A-Za-z0-9._/-]+$'
         and logo !~ '\.\.')) not valid;
