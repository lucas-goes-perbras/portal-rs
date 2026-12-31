-- ============================================================
-- GESTOR DE DEMONSTRAÇÃO (dados fictícios, pra gravar vídeo de orientação)
--
-- ANTES: crie o login em Supabase > Authentication > Users > Add user
--   e-mail: gestor.demo@example.com   (domínio de exemplo, não recebe e-mail)
--   senha:  escolha uma  ·  marque "Auto Confirm User"
-- DEPOIS: rode este arquivo inteiro no SQL Editor. Pode rodar de novo:
--   ele apaga a demonstração anterior e cria de novo.
-- PRA APAGAR TUDO no fim: rode só o bloco "LIMPEZA" lá embaixo
--   e apague o usuário em Authentication > Users.
-- ============================================================
do $$
declare
  v_nome  text := 'Gestor Demonstração';
  v_email text := 'gestor.demo@example.com';
  v_uid   uuid;
  v_pid   uuid;
  v_ano   int  := extract(year from current_date)::int;
  hoje    date := current_date;
begin
  select id into v_uid from auth.users where email = v_email;
  if v_uid is null then
    raise exception 'Crie primeiro o usuário % em Authentication > Users (Add user).', v_email;
  end if;

  -- limpa uma demonstração anterior
  delete from public.pdi where gestor_nome = v_nome;
  delete from public.monitorias where gestor_nome = v_nome;
  delete from public.monitoria_consolidado where gestor_nome = v_nome;
  delete from public.pessoas where nome = v_nome;   -- leva junto rh, perfil, trajetória, trilha, auxílios

  -- pessoa + login como gestor
  insert into public.pessoas (nome, email) values (v_nome, v_email) returning id into v_pid;
  insert into public.profiles (id, role, gestor_nome, pessoa_id) values (v_uid, 'gestor', v_nome, v_pid)
  on conflict (id) do update set role = 'gestor', gestor_nome = excluded.gestor_nome, pessoa_id = excluded.pessoa_id;

  -- dados de RH (sem matrícula, pra não buscar nada no perbras.info; sem salário)
  insert into public.pessoas_rh (pessoa_id, nome_completo, cargo, admissao, tipo_gestor, nascimento, estabelecimento, uf)
  values (v_pid, 'Gestor Demonstração da Silva', 'GESTOR JUNIOR 1', hoje - 400, 'Técnico',
          make_date(1990, extract(month from hoje)::int, least(extract(day from hoje)::int, 28)),
          'Contrato Exemplo - Unidade Demonstração', 'RJ');

  -- perfil "Quem sou eu"
  insert into public.quem_sou_eu (pessoa_id, formacao, complementar, idiomas) values (v_pid,
    '[{"curso":"Engenharia de Produção","instituicao":"Universidade Exemplo","ano":"2013"}]',
    '[{"tipo":"MBA","nome":"Gestão de Projetos","instituicao":"Faculdade Exemplo","ano":"2018"},
      {"tipo":"Certificação","nome":"Liderança de Equipes","instituicao":"Instituto Exemplo","ano":"2022"}]',
    '[{"idioma":"Inglês","nivel":"Intermediário"},{"idioma":"Espanhol","nivel":"Básico"}]');

  -- trajetória
  insert into public.trajetoria_marcos (pessoa_id, data, titulo, descricao) values
    (v_pid, hoje - 400, 'Chegada na Perbras', 'Início como gestor júnior na Unidade Demonstração.'),
    (v_pid, hoje - 200, 'Primeira equipe própria', 'Passou a liderar uma equipe de 12 pessoas.'),
    (v_pid, hoje - 30,  'Meta de segurança batida', 'Seis meses sem acidentes com afastamento na equipe.');

  -- PDI: uma ação concluída, uma em andamento, uma atrasada e uma ainda não iniciada
  insert into public.pdi (ano, gestor_nome, gestor_email, unidade, canal_mapeamento, origem_acao,
      competencia_desenvolvimento, tipo_necessidade, direcao_crescimento, acao, detalhe_desenvolvimento,
      objetivo_carreira, diagnostico, data_inicio, data_termino_programada, status_acao,
      concluido_em, conclusao_comentario, conclusao_nps) values
    (v_ano, v_nome, v_email, 'Unidade Demonstração', 'Monitoria', 'Feedback da monitoria',
      'Comunicação', 'Melhorar Habilidades/Competências', 'Minha equipe precisa evoluir',
      'Fazer o curso CNV - Comunicação Não Violenta', 'Aplicar a CNV nas conversas de feedback com a equipe.',
      'Ser gestor pleno em 2 anos', 'Conversas difíceis com a equipe ainda geram conflito.',
      hoje - 90, hoje - 45, 'Concluído', now() - interval '50 days', 'Curso ótimo, já usei nos feedbacks.', 9),
    (v_ano, v_nome, v_email, 'Unidade Demonstração', 'Avaliação 360°', 'Resultado da 360',
      'Organização', 'Organização/processo', 'Quero melhorar meu desempenho',
      'Montar rotina semanal de planejamento com a equipe', 'Reunião de 30 min toda segunda com as prioridades da semana.',
      'Ser gestor pleno em 2 anos', 'Prioridades mudam muito e a equipe se perde.',
      hoje - 20, hoje + 25, 'Em andamento', null, null, null),
    (v_ano, v_nome, v_email, 'Unidade Demonstração', 'Psicologia no Campo', 'Conversa com a psicologia',
      'Liderança', 'Comportamento/Atitude', 'Quero crescer na empresa',
      'Fazer 1:1 mensal com cada liderado', 'Conversa individual de 20 minutos por mês.',
      'Ser gestor pleno em 2 anos', 'Pouco acompanhamento individual da equipe.',
      hoje - 60, hoje - 5, 'Em andamento', null, null, null),
    (v_ano, v_nome, v_email, 'Unidade Demonstração', 'Monitoria', 'Sugestão do monitor',
      'Conhecimento técnico', 'Falta de conhecimento técnico', 'Quero me preparar para novos desafios',
      'Fazer o curso NR-17 - Ergonomia', 'Curso EAD no próprio portal.',
      'Ser gestor pleno em 2 anos', 'Pouco domínio das normas de ergonomia.',
      hoje + 10, hoje + 60, 'Não iniciado', null, null, null);

  -- Monitoria: duas avaliações e o consolidado publicado (é o que o gestor vê)
  insert into public.monitorias (monitor_nome, gestor_nome, unidade, duracao,
      nota_postura, coment_postura, nota_busca_info, coment_busca_info, nota_organizacao, coment_organizacao,
      nota_resolutivo, coment_resolutivo, nota_questionamento, coment_questionamento, nota_lideranca, coment_lideranca,
      nota_comunicacao, coment_comunicacao, nota_aprendizado, coment_aprendizado, nota_humildade, coment_humildade,
      nota_perfil_valores, coment_perfil_valores, pontos_melhoria, nps) values
    ('Monitor Exemplo 1', v_nome, 'Unidade Demonstração', '3 meses',
      5, 'Postura exemplar.', 4, 'Busca informação quando precisa.', 3, 'Ainda se perde nas prioridades.',
      4, 'Resolve bem os problemas do dia a dia.', 4, 'Faz boas perguntas.', 4, 'Equipe confia nele.',
      3, 'Pode ser mais claro nas orientações.', 5, 'Aprende rápido.', 5, 'Aceita bem os feedbacks.',
      5, 'Alinhado aos valores da empresa.', 'Planejamento da semana e comunicação com a equipe.', 9),
    ('Monitor Exemplo 2', v_nome, 'Unidade Demonstração', '3 meses',
      5, 'Muito respeitoso.', 4, 'Procura os setores certos.', 4, 'Melhorou a organização.',
      4, 'Toma decisões com segurança.', 3, 'Pode questionar mais os processos.', 4, 'Lidera pelo exemplo.',
      4, 'Comunicação melhorou bastante.', 4, 'Interessado em aprender.', 5, 'Humilde e aberto.',
      5, 'Vive os valores.', 'Delegar mais e acompanhar a equipe de perto.', 9);

  insert into public.monitoria_consolidado (gestor_nome, pilares, media_geral, n_monitorias, resumo,
      pontos_positivos, pontos_desenvolver, status, publicado_em) values
    (v_nome,
     '[{"pilar":"Postura e Valores","media":5.0},{"pilar":"Aprendizado","media":4.0},
       {"pilar":"Execução","media":3.75},{"pilar":"Liderança e Comunicação","media":3.75}]',
     4.2, 2,
     'Gestor com postura e valores muito fortes, aprende rápido e tem a confiança da equipe. O foco agora é organizar melhor as prioridades da semana e deixar as orientações mais claras.',
     '["Postura e alinhamento aos valores","Aprende rápido e aceita feedback","Confiança da equipe"]',
     '["Planejamento e prioridades da semana","Clareza nas orientações","Delegar e acompanhar de perto"]',
     'publicado', now());

  -- Trilha: algumas etapas já concluídas (mostra o progresso e as validades)
  insert into public.trilha_progresso (pessoa_id, etapa_id, concluido_em, comentario)
  select v_pid, e.id, hoje - (row_number() over (order by e.ordem))::int * 40, 'Exemplo para demonstração.'
  from public.trilha_etapas e
  where e.ativo and e.nome in ('INTEGRAÇÃO SGI PERBRAS', 'CNV - COMUNICAÇÃO NÃO VIOLENTA', 'BOAS PRÁTICAS EM UMA REUNIÃO');
  insert into public.trilha_progresso (pessoa_id, etapa_id, concluido_em, comentario)
  select v_pid, e.id, hoje - 120, 'Exemplo para demonstração.'
  from (select id from public.trilha_etapas
        where ativo and categoria not in ('Cursos EAD', 'Externo') order by ordem limit 3) e
  on conflict (pessoa_id, etapa_id) do nothing;

  -- Auxílio (fictício)
  insert into public.auxilios (pessoa_id, tipo, valor, recorrencia, inicio, regiao, cidade, porte, observacao)
  values (v_pid, 'Auxílio Mobilidade', 500, 'Mensal', hoje - 300, 'Sudeste', 'Macaé', 'Médio porte', 'Exemplo para demonstração.');

  raise notice 'Pronto: % (pessoa %).', v_nome, v_pid;
end $$;

notify pgrst, 'reload schema';

-- ============================================================
-- LIMPEZA (quando não precisar mais da demonstração) — descomente e rode:
-- delete from public.pdi where gestor_nome = 'Gestor Demonstração';
-- delete from public.monitorias where gestor_nome = 'Gestor Demonstração';
-- delete from public.monitoria_consolidado where gestor_nome = 'Gestor Demonstração';
-- delete from public.profiles where gestor_nome = 'Gestor Demonstração';
-- delete from public.pessoas where nome = 'Gestor Demonstração';
-- Depois apague o usuário gestor.demo@example.com em Authentication > Users.
-- ============================================================
