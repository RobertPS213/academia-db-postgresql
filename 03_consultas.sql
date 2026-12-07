-- ----------------------------------------------------------------------------
-- 1. ALUNOS (aluno)
-- ----------------------------------------------------------------------------

-- Distribuição de matrículas por status

SELECT 
	status_matricula AS "Status da matrícula",
	COUNT(idaluno) AS "Quantidade de alunos"
FROM
	aluno
GROUP BY
	status_matricula;

-- Aniversariantes do mês

SELECT
	nome AS "Nome",
	telefone AS "Telefone",
	data_nascimento "Data de nascimento"
FROM
	aluno
WHERE
	EXTRACT(MONTH FROM data_nascimento) = EXTRACT(MONTH FROM CURRENT_DATE);

-- Alunos ativos sem treino vigente

SELECT
    a.idaluno AS "ID",
    a.nome AS "Nome",
    a.numero_matricula AS "Número da matrícula",
    a.status_matricula AS "Status da matrícula"
FROM
    aluno AS a
LEFT OUTER JOIN
    ficha_treino AS ft ON a.idaluno = ft.aluno_id AND ft.ativa = TRUE
WHERE
    a.status_matricula = 'ATIVA'
    AND ft.idfichatreino IS NULL;

-- ----------------------------------------------------------------------------
-- 2. EQUIPE E CARGOS (cargo + funcionario)
-- ----------------------------------------------------------------------------

-- Folha salarial por cargo

SELECT
    c.idcargo AS "ID do cargo",
    c.nome AS "Cargo",
    COUNT(f.idfuncionario) AS "Quantidade de funcionários",
    COALESCE(SUM(c.salario_base), 0.00) AS "Salário total"
FROM
    cargo AS c
LEFT OUTER JOIN
    funcionario AS f ON c.idcargo = f.cargo_id AND f.ativo = TRUE
GROUP BY
    c.idcargo, c.nome
ORDER BY
    "Salário total" DESC;

-- Instrutores habilitados(que possuem CREF) - Instrutor de musculação

SELECT
	f.nome AS "Nome",
	c.nome AS "Cargo",
	f.ativo AS "Ativo",
	f.cref AS "CREF"
FROM
	funcionario AS f
LEFT OUTER JOIN
	cargo AS c ON f.cargo_id = c.idcargo
WHERE
	f.cref IS NOT NULL AND f.ativo = 'true' AND f.cargo_id = 1;

-- Instrutores habilitados(que possuem CREF) - Personal Trainer

SELECT
	f.nome AS "Nome",
	c.nome AS "Cargo",
	f.ativo AS "Ativo",
	f.cref AS "CREF"
FROM
	funcionario AS f
LEFT OUTER JOIN
	cargo AS c ON f.cargo_id = c.idcargo
WHERE
	f.cref IS NOT NULL AND f.ativo = 'true' AND f.cargo_id = 2;

-- ----------------------------------------------------------------------------
-- 3. FINANCEIRO E PLANOS (plano + forma_pagamento + pagamento)
-- ----------------------------------------------------------------------------

-- Faturamento total por mês/ano (apenas pagamentos efetivados)

SELECT
    TO_CHAR(data_pagamento, 'YYYY-MM') AS "Ano/Mês",
    COUNT(idpagamento) AS "Qtd. Pagamentos",
    SUM(valor_pago) AS "Faturamento Total (R$)"
FROM
    pagamento
WHERE
    status = 'PAGO'
GROUP BY
    TO_CHAR(data_pagamento, 'YYYY-MM')
ORDER BY
    "Ano/Mês" ASC;

-- Receita por forma de pagamento

SELECT
    fp.descricao AS "Forma de Pagamento",
    COUNT(p.idpagamento) AS "Qtd. Transações",
    SUM(p.valor_pago) AS "Total Arrecadado (R$)",
    ROUND(AVG(p.valor_pago), 2) AS "Ticket Médio (R$)"
FROM
    forma_pagamento AS fp
LEFT JOIN
    pagamento AS p ON fp.idformapagamento = p.forma_pagamento_id AND p.status = 'PAGO'
GROUP BY
    fp.idformapagamento, fp.descricao
ORDER BY
    "Total Arrecadado (R$)" DESC NULLS LAST;

-- Popularidade dos planos (quantidade de vendas e receita gerada)

SELECT
    pl.nome AS "Plano",
    pl.duracao_meses AS "Duração (Meses)",
    COUNT(p.idpagamento) AS "Qtd. Contratações",
    COALESCE(SUM(p.valor_pago), 0.00) AS "Receita Total (R$)"
FROM
    plano AS pl
LEFT JOIN
    pagamento AS p ON pl.idplano = p.plano_id AND p.status = 'PAGO'
GROUP BY
    pl.idplano, pl.nome, pl.duracao_meses
ORDER BY
    "Qtd. Contratações" DESC, "Receita Total (R$)" DESC;

-- Relatório de inadimplência (pagamentos atrasados ou pendentes)

SELECT
    a.numero_matricula AS "Matrícula",
    a.nome AS "Aluno",
    a.telefone AS "Telefone",
    pl.nome AS "Plano",
    p.data_vencimento AS "Vencimento",
    p.valor_pago AS "Valor (R$)",
    p.status AS "Status",
    GREATEST(CURRENT_DATE - p.data_vencimento, 0) AS "Dias em Atraso"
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


-- ----------------------------------------------------------------------------
-- 4. AVALIAÇÃO FÍSICA (avaliacao_fisica + aluno + funcionario)
-- ----------------------------------------------------------------------------

-- Evolução individual do aluno (comparando a primeira e a última avaliação)

WITH avaliacoes_ordenadas AS (
    SELECT
        af.aluno_id,
        a.nome AS nome_aluno,
        af.data_avaliacao,
        af.peso_kg,
        af.percentual_gordura,
        af.massa_magra_kg,
        FIRST_VALUE(af.peso_kg) OVER (PARTITION BY af.aluno_id ORDER BY af.data_avaliacao ASC) AS peso_inicial,
        LAST_VALUE(af.peso_kg) OVER (PARTITION BY af.aluno_id ORDER BY af.data_avaliacao ASC ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS peso_atual,
        FIRST_VALUE(af.percentual_gordura) OVER (PARTITION BY af.aluno_id ORDER BY af.data_avaliacao ASC) AS bf_inicial,
        LAST_VALUE(af.percentual_gordura) OVER (PARTITION BY af.aluno_id ORDER BY af.data_avaliacao ASC ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS bf_atual,
        FIRST_VALUE(af.massa_magra_kg) OVER (PARTITION BY af.aluno_id ORDER BY af.data_avaliacao ASC) AS massa_inicial,
        LAST_VALUE(af.massa_magra_kg) OVER (PARTITION BY af.aluno_id ORDER BY af.data_avaliacao ASC ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS massa_atual,
        COUNT(*) OVER (PARTITION BY af.aluno_id) AS total_avaliacoes
    FROM
        avaliacao_fisica AS af
    INNER JOIN
        aluno AS a ON af.aluno_id = a.idaluno
)
SELECT DISTINCT
    nome_aluno AS "Aluno",
    total_avaliacoes AS "Qtd. Avaliações",
    peso_inicial AS "Peso Inicial (kg)",
    peso_atual AS "Peso Atual (kg)",
    (peso_atual - peso_inicial) AS "Dif. Peso (kg)",
    bf_inicial AS "% Gordura Inicial",
    bf_atual AS "% Gordura Atual",
    (bf_atual - bf_inicial) AS "Dif. Gordura (%)",
    (massa_atual - massa_inicial) AS "Dif. Massa Magra (kg)"
FROM
    avaliacoes_ordenadas
WHERE
    total_avaliacoes > 1
ORDER BY
    nome_aluno ASC;

-- Produtividade dos avaliadores (avaliações realizadas por instrutor)

SELECT
    f.nome AS "Instrutor",
    f.cref AS "CREF",
    COUNT(af.idavaliacaofisica) AS "Avaliações Realizadas"
FROM
    funcionario AS f
INNER JOIN
    avaliacao_fisica AS af ON f.idfuncionario = af.funcionario_id
GROUP BY
    f.idfuncionario, f.nome, f.cref
ORDER BY
    "Avaliações Realizadas" DESC;


-- ----------------------------------------------------------------------------
-- 5. TREINOS E EXERCÍCIOS (grupo_muscular + exercicio + ficha_treino)
-- ----------------------------------------------------------------------------

-- Catálogo de exercícios por grupo muscular (primário e secundário)

SELECT
    gm.nome AS "Grupo Muscular",
    egm.tipo_ativacao AS "Ativação",
    e.nome AS "Exercício"
FROM
    grupo_muscular AS gm
INNER JOIN
    exercicio_grupo_muscular AS egm ON gm.idgrupomuscular = egm.grupo_muscular_id
INNER JOIN
    exercicio AS e ON egm.exercicio_id = e.idexercicio
ORDER BY
    gm.nome ASC, egm.tipo_ativacao ASC, e.nome ASC;

-- Exercícios mais prescritos nas fichas ativas

SELECT
    e.nome AS "Exercício",
    COUNT(fte.idfichatreinoexercicio) AS "Vezes Prescrito",
    ROUND(AVG(fte.carga_kg), 2) AS "Carga Média (kg)"
FROM
    exercicio AS e
INNER JOIN
    ficha_treino_exercicio AS fte ON e.idexercicio = fte.exercicio_id
INNER JOIN
    ficha_treino AS ft ON fte.ficha_treino_id = ft.idfichatreino
WHERE
    ft.ativa = TRUE
GROUP BY
    e.idexercicio, e.nome
ORDER BY
    "Vezes Prescrito" DESC, e.nome ASC;

-- Fichas ativas próximas do vencimento (vencem nos próximos 7 dias ou já venceram)

SELECT
    a.nome AS "Aluno",
    a.telefone AS "Telefone",
    ft.nome_ficha AS "Ficha",
    f.nome AS "Instrutor Responsável",
    ft.data_fim AS "Data de Término",
    (ft.data_fim - CURRENT_DATE) AS "Dias Restantes"
FROM
    ficha_treino AS ft
INNER JOIN
    aluno AS a ON ft.aluno_id = a.idaluno
INNER JOIN
    funcionario AS f ON ft.funcionario_id = f.idfuncionario
WHERE
    ft.ativa = TRUE
    AND ft.data_fim IS NOT NULL
    AND ft.data_fim <= (CURRENT_DATE + INTERVAL '7 days')
ORDER BY
    ft.data_fim ASC;


-- ----------------------------------------------------------------------------
-- 6. EQUIPAMENTOS E MANUTENÇÃO (equipamento + manutencao)
-- ----------------------------------------------------------------------------

-- Custo total de manutenção por equipamento

SELECT
    eq.nome AS "Equipamento",
    eq.marca AS "Marca",
    eq.status AS "Status Atual",
    COUNT(m.idmanutencao) AS "Qtd. Manutenções",
    COALESCE(SUM(m.custo), 0.00) AS "Custo Total (R$)"
FROM
    equipamento AS eq
LEFT JOIN
    manutencao AS m ON eq.idequipamento = m.equipamento_id
GROUP BY
    eq.idequipamento, eq.nome, eq.marca, eq.status
ORDER BY
    "Custo Total (R$)" DESC;

-- Comparativo: Manutenção Preventiva vs. Corretiva

SELECT
    tipo AS "Tipo de Manutenção",
    COUNT(idmanutencao) AS "Quantidade",
    SUM(custo) AS "Custo Total (R$)",
    ROUND(AVG(custo), 2) AS "Custo Médio (R$)"
FROM
    manutencao
GROUP BY
    tipo
ORDER BY
    "Custo Total (R$)" DESC;

-- Equipamentos indisponíveis e motivo da última manutenção

SELECT DISTINCT ON (eq.idequipamento)
    eq.nome AS "Equipamento",
    eq.marca AS "Marca",
    eq.numero_serie AS "Nº de Série",
    eq.status AS "Status",
    m.tipo AS "Última Manutenção",
    m.data_manutencao AS "Data",
    m.descricao AS "Motivo / Diagnóstico"
FROM
    equipamento AS eq
LEFT JOIN
    manutencao AS m ON eq.idequipamento = m.equipamento_id
WHERE
    eq.status IN ('EM_MANUTENCAO', 'INATIVO')
ORDER BY
    eq.idequipamento, m.data_manutencao DESC;