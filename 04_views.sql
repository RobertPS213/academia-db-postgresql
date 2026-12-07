-- 1. View de Alunos Inadimplentes ou com Pagamentos Pendentes

CREATE OR REPLACE VIEW vw_alunos_inadimplentes AS
SELECT
    p.idpagamento AS id_pagamento,
    a.numero_matricula,
    a.nome AS nome_aluno,
    a.telefone,
    a.email,
    pl.nome AS nome_plano,
    p.data_vencimento,
    p.valor_pago AS valor_devido,
    p.status AS status_pagamento,
    GREATEST(CURRENT_DATE - p.data_vencimento, 0) AS dias_em_atraso
FROM
    pagamento AS p
INNER JOIN
    aluno AS a ON p.aluno_id = a.idaluno
INNER JOIN
    plano AS pl ON p.plano_id = pl.idplano
WHERE
    p.status IN ('ATRASADO', 'PENDENTE')
ORDER BY
    p.data_vencimento ASC;

-- 2. View da Ficha de Treino Completa (Espelho de Treino do Aluno)

CREATE OR REPLACE VIEW vw_ficha_treino_completa AS
SELECT
    ft.idfichatreino AS id_ficha,
    a.numero_matricula,
    a.nome AS nome_aluno,
    f.nome AS instrutor_responsavel,
    f.cref AS cref_instrutor,
    ft.nome_ficha,
    ft.objetivo,
    ft.data_inicio,
    ft.data_fim,
    ft.ativa AS ficha_ativa,
    fte.ordem,
    e.nome AS exercicio,
    fte.series,
    fte.repeticoes,
    fte.carga_kg,
    fte.descanso_segundos,
    fte.observacao
FROM
    ficha_treino AS ft
INNER JOIN
    aluno AS a ON ft.aluno_id = a.idaluno
INNER JOIN
    funcionario AS f ON ft.funcionario_id = f.idfuncionario
INNER JOIN
    ficha_treino_exercicio AS fte ON ft.idfichatreino = fte.ficha_treino_id
INNER JOIN
    exercicio AS e ON fte.exercicio_id = e.idexercicio
ORDER BY
    a.nome ASC, ft.idfichatreino ASC, fte.ordem ASC;

-- 3. View do Histórico de Manutenção de Equipamentos

CREATE OR REPLACE VIEW vw_historico_manutencao_equipamentos AS
SELECT
    m.idmanutencao AS id_manutencao,
    eq.nome AS equipamento,
    eq.marca,
    eq.numero_serie,
    eq.status AS status_equipamento,
    m.tipo AS tipo_manutencao,
    m.data_manutencao,
    m.descricao,
    m.custo
FROM
    manutencao AS m
INNER JOIN
    equipamento AS eq ON m.equipamento_id = eq.idequipamento
ORDER BY
    m.data_manutencao DESC;

-- 4. View de Resumo Financeiro por Plano e Forma de Pagamento

CREATE OR REPLACE VIEW vw_resumo_financeiro_planos AS
SELECT
    pl.nome AS plano,
    pl.duracao_meses,
    fp.descricao AS forma_pagamento,
    COUNT(p.idpagamento) AS total_vendas,
    SUM(p.valor_pago) AS total_arrecadado,
    ROUND(AVG(p.valor_pago), 2) AS ticket_medio
FROM
    pagamento AS p
INNER JOIN
    plano AS pl ON p.plano_id = pl.idplano
INNER JOIN
    forma_pagamento AS fp ON p.forma_pagamento_id = fp.idformapagamento
WHERE
    p.status = 'PAGO'
GROUP BY
    pl.idplano, pl.nome, pl.duracao_meses, fp.idformapagamento, fp.descricao
ORDER BY
    total_arrecadado DESC;

-- 5. View da Equipe Ativa e Tempo de Casa

CREATE OR REPLACE VIEW vw_equipe_ativa AS
SELECT
    f.idfuncionario AS id_funcionario,
    f.nome AS colaborador,
    c.nome AS cargo,
    COALESCE(f.cref, 'Não aplicável') AS cref,
    f.telefone,
    f.data_contratacao,
    AGE(CURRENT_DATE, f.data_contratacao) AS tempo_de_casa,
    c.salario_base
FROM
    funcionario AS f
INNER JOIN
    cargo AS c ON f.cargo_id = c.idcargo
WHERE
    f.ativo = TRUE
ORDER BY
    c.nome ASC, f.nome ASC;