-- 1. Função de Cálculo Biométrico: IMC e Classificação OMS
-- Uso: SELECT * FROM fn_calcular_imc(88.0, 1.79);

CREATE OR REPLACE FUNCTION fn_calcular_imc(
    p_peso_kg NUMERIC,
    p_altura_m NUMERIC
)
RETURNS TABLE (
    imc NUMERIC(5,2),
    classificacao VARCHAR(40)
)
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_imc NUMERIC(5,2);
BEGIN
    IF p_peso_kg IS NULL OR p_peso_kg <= 0 OR p_altura_m IS NULL OR p_altura_m <= 0 THEN
        RAISE EXCEPTION 'Peso e altura devem ser valores positivos maiores que zero.';
    END IF;

    v_imc := ROUND(p_peso_kg / (p_altura_m * p_altura_m), 2);

    RETURN QUERY
    SELECT
        v_imc,
        CASE
            WHEN v_imc < 18.5 THEN 'Abaixo do peso'::VARCHAR(40)
            WHEN v_imc < 25.0 THEN 'Peso normal'::VARCHAR(40)
            WHEN v_imc < 30.0 THEN 'Sobrepeso'::VARCHAR(40)
            WHEN v_imc < 35.0 THEN 'Obesidade Grau I'::VARCHAR(40)
            WHEN v_imc < 40.0 THEN 'Obesidade Grau II'::VARCHAR(40)
            ELSE 'Obesidade Grau III'::VARCHAR(40)
        END;
END;
$$;

-- 2. Função de Controle de Acesso (Catraca): Verifica se o aluno está apto a treinar
-- Valida se a matrícula está ATIVA e se não há mensalidades com status ATRASADO.
-- Uso: SELECT fn_aluno_apto_acesso(1);

CREATE OR REPLACE FUNCTION fn_aluno_apto_acesso(p_aluno_id INTEGER)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_status_matricula VARCHAR(20);
    v_possui_atraso BOOLEAN;
BEGIN
    SELECT status_matricula
      INTO v_status_matricula
      FROM aluno
     WHERE idaluno = p_aluno_id;

    -- Se o aluno não existir ou a matrícula não estiver ATIVA, bloqueia acesso
    IF NOT FOUND OR v_status_matricula <> 'ATIVA' THEN
        RETURN FALSE;
    END IF;

    -- Verifica se existe algum pagamento vencido/atrasado
    SELECT EXISTS (
        SELECT 1
          FROM pagamento
         WHERE aluno_id = p_aluno_id
           AND status = 'ATRASADO'
    ) INTO v_possui_atraso;

    RETURN NOT v_possui_atraso;
END;
$$;

-- 3. Função de Evolução Física: Compara primeira e última avaliação do aluno
-- Uso: SELECT * FROM fn_evolucao_fisica_aluno(1);

CREATE OR REPLACE FUNCTION fn_evolucao_fisica_aluno(p_aluno_id INTEGER)
RETURNS TABLE (
    nome_aluno VARCHAR(150),
    total_avaliacoes BIGINT,
    data_primeira DATE,
    data_ultima DATE,
    variacao_peso_kg NUMERIC(5,2),
    variacao_gordura_pct NUMERIC(5,2),
    variacao_massa_magra_kg NUMERIC(5,2)
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN QUERY
    WITH historico AS (
        SELECT
            a.nome,
            af.data_avaliacao,
            af.peso_kg,
            af.percentual_gordura,
            af.massa_magra_kg,
            FIRST_VALUE(af.data_avaliacao) OVER (ORDER BY af.data_avaliacao ASC) AS dt_ini,
            LAST_VALUE(af.data_avaliacao) OVER (ORDER BY af.data_avaliacao ASC ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS dt_fim,
            FIRST_VALUE(af.peso_kg) OVER (ORDER BY af.data_avaliacao ASC) AS peso_ini,
            LAST_VALUE(af.peso_kg) OVER (ORDER BY af.data_avaliacao ASC ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS peso_fim,
            FIRST_VALUE(af.percentual_gordura) OVER (ORDER BY af.data_avaliacao ASC) AS bf_ini,
            LAST_VALUE(af.percentual_gordura) OVER (ORDER BY af.data_avaliacao ASC ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS bf_fim,
            FIRST_VALUE(af.massa_magra_kg) OVER (ORDER BY af.data_avaliacao ASC) AS mm_ini,
            LAST_VALUE(af.massa_magra_kg) OVER (ORDER BY af.data_avaliacao ASC ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS mm_fim,
            COUNT(*) OVER () AS qtd
        FROM avaliacao_fisica AS af
        INNER JOIN aluno AS a ON af.aluno_id = a.idaluno
        WHERE af.aluno_id = p_aluno_id
    )
    SELECT DISTINCT
        h.nome,
        h.qtd,
        h.dt_ini,
        h.dt_fim,
        (h.peso_fim - h.peso_ini)::NUMERIC(5,2),
        (h.bf_fim - h.bf_ini)::NUMERIC(5,2),
        (h.mm_fim - h.mm_ini)::NUMERIC(5,2)
    FROM historico AS h;
END;
$$;

-- 4. Função Financeira de Equipamentos: Custo acumulado de manutenção
-- Uso: SELECT fn_custo_total_equipamento(1);

CREATE OR REPLACE FUNCTION fn_custo_total_equipamento(p_equipamento_id INTEGER)
RETURNS NUMERIC(10,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_total NUMERIC(10,2);
BEGIN
    SELECT COALESCE(SUM(custo), 0.00)
      INTO v_total
      FROM manutencao
     WHERE equipamento_id = p_equipamento_id;

    RETURN v_total;
END;
$$;

-- 5. Função de Faturamento por Período: Receita efetivada entre duas datas
-- Uso: SELECT fn_faturamento_periodo('2026-01-01', '2026-12-31');

CREATE OR REPLACE FUNCTION fn_faturamento_periodo(
    p_data_inicio DATE,
    p_data_fim DATE
)
RETURNS NUMERIC(12,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_faturamento NUMERIC(12,2);
BEGIN
    IF p_data_inicio > p_data_fim THEN
        RAISE EXCEPTION 'A data inicial (%) não pode ser maior que a data final (%).', p_data_inicio, p_data_fim;
    END IF;

    SELECT COALESCE(SUM(valor_pago), 0.00)
      INTO v_faturamento
      FROM pagamento
     WHERE status = 'PAGO'
       AND data_pagamento BETWEEN p_data_inicio AND p_data_fim;

    RETURN v_faturamento;
END;
$$;

-- 6. Função de Volume de Treino: Calcula a tonelagem total (séries x reps x carga) de uma ficha
-- Ignora exercícios com repetições não numéricas (ex: '15 min', 'Até a falha') com segurança.
-- Uso: SELECT fn_volume_total_ficha(1);

CREATE OR REPLACE FUNCTION fn_volume_total_ficha(p_ficha_id INTEGER)
RETURNS NUMERIC(12,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_tonelagem NUMERIC(12,2);
BEGIN
    SELECT COALESCE(
        SUM(
            fte.series
            * (fte.repeticoes)::INTEGER
            * COALESCE(fte.carga_kg, 0)
        ), 0.00
    )
    INTO v_tonelagem
    FROM ficha_treino_exercicio AS fte
    WHERE fte.ficha_treino_id = p_ficha_id
      AND fte.repeticoes ~ '^[0-9]+$';

    RETURN v_tonelagem;
END;
$$;