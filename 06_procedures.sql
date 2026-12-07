-- 1. Procedure: Dar baixa em pagamento e reativar matrícula automaticamente
-- Atualiza o status do pagamento para 'PAGO', registra a data e a forma de pagamento.
-- Se o aluno estava com status 'INATIVA' ou 'TRANCADA' e não possui outros atrasos, reativa a matrícula.
-- Uso: CALL sp_registrar_pagamento(1, 2, 129.90);

CREATE OR REPLACE PROCEDURE sp_registrar_pagamento(
    p_pagamento_id INTEGER,
    p_forma_pagamento_id INTEGER,
    p_valor_pago NUMERIC(10,2)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_aluno_id INTEGER;
    v_status_atual VARCHAR(20);
    v_outros_atrasos BOOLEAN;
BEGIN
    IF p_valor_pago IS NULL OR p_valor_pago <= 0 THEN
        RAISE EXCEPTION 'O valor pago deve ser maior que zero.';
    END IF;

    -- Busca dados do pagamento
    SELECT aluno_id, status
      INTO v_aluno_id, v_status_atual
      FROM pagamento
     WHERE idpagamento = p_pagamento_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pagamento ID % não encontrado.', p_pagamento_id;
    END IF;

    IF v_status_atual = 'PAGO' THEN
        RAISE EXCEPTION 'O pagamento ID % já se encontra quitado.', p_pagamento_id;
    END IF;

    -- Efetiva a baixa do pagamento
    UPDATE pagamento
       SET forma_pagamento_id = p_forma_pagamento_id,
           valor_pago = p_valor_pago,
           data_pagamento = CURRENT_DATE,
           status = 'PAGO'
     WHERE idpagamento = p_pagamento_id;

    -- Verifica se restou algum outro pagamento atrasado para o mesmo aluno
    SELECT EXISTS (
        SELECT 1
          FROM pagamento
         WHERE aluno_id = v_aluno_id
           AND status = 'ATRASADO'
    ) INTO v_outros_atrasos;

    -- Se não houver mais atrasos, garante que a matrícula esteja ATIVA
    IF NOT v_outros_atrasos THEN
        UPDATE aluno
           SET status_matricula = 'ATIVA'
         WHERE idaluno = v_aluno_id
           AND status_matricula <> 'ATIVA';
    END IF;

    RAISE NOTICE 'Pagamento ID % baixado com sucesso para o aluno ID %.', p_pagamento_id, v_aluno_id;
END;
$$;


-- 2. Procedure: Criar nova ficha de treino inativando as anteriores do aluno
-- Valida se o aluno está ATIVO e se o instrutor possui CREF ativo antes de prescrever.
-- Uso: CALL sp_criar_nova_ficha_treino(1, 1, 'Hipertrofia ABC - Fase 2', 'Hipertrofia', 60);

CREATE OR REPLACE PROCEDURE sp_criar_nova_ficha_treino(
    p_aluno_id INTEGER,
    p_funcionario_id INTEGER,
    p_nome_ficha VARCHAR(100),
    p_objetivo VARCHAR(100),
    p_duracao_dias INTEGER DEFAULT 60
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status_aluno VARCHAR(20);
    v_instrutor_ativo BOOLEAN;
    v_cref VARCHAR(20);
BEGIN
    -- Valida situação do aluno
    SELECT status_matricula
      INTO v_status_aluno
      FROM aluno
     WHERE idaluno = p_aluno_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Aluno ID % não encontrado.', p_aluno_id;
    END IF;

    IF v_status_aluno <> 'ATIVA' THEN
        RAISE EXCEPTION 'Não é possível prescrever treino: matrícula do aluno está %.', v_status_aluno;
    END IF;

    -- Valida habilitação profissional do instrutor (CREF obrigatório)
    SELECT ativo, cref
      INTO v_instrutor_ativo, v_cref
      FROM funcionario
     WHERE idfuncionario = p_funcionario_id;

    IF NOT FOUND OR v_instrutor_ativo = FALSE THEN
        RAISE EXCEPTION 'Instrutor ID % não encontrado ou inativo.', p_funcionario_id;
    END IF;

    IF v_cref IS NULL OR TRIM(v_cref) = '' THEN
        RAISE EXCEPTION 'Funcionário ID % não possui CREF cadastrado para prescrever treinos.', p_funcionario_id;
    END IF;

    -- Inativa fichas vigentes anteriores do aluno
    UPDATE ficha_treino
       SET ativa = FALSE,
           data_fim = COALESCE(data_fim, CURRENT_DATE)
     WHERE aluno_id = p_aluno_id
       AND ativa = TRUE;

    -- Insere a nova ficha ativa
    INSERT INTO ficha_treino (
        aluno_id,
        funcionario_id,
        nome_ficha,
        objetivo,
        data_inicio,
        data_fim,
        ativa
    ) VALUES (
        p_aluno_id,
        p_funcionario_id,
        p_nome_ficha,
        p_objetivo,
        CURRENT_DATE,
        CURRENT_DATE + p_duracao_dias,
        TRUE
    );

    RAISE NOTICE 'Nova ficha "%" criada e ativada para o aluno ID %.', p_nome_ficha, p_aluno_id;
END;
$$;

-- 3. Procedure: Registrar manutenção corretiva e interditar equipamento
-- Insere o registro de manutenção e altera o status do aparelho para 'EM_MANUTENCAO' atomicamente.
-- Uso: CALL sp_registrar_manutencao_corretiva(1, 'Troca do cabo de aço principal', 350.00);

CREATE OR REPLACE PROCEDURE sp_registrar_manutencao_corretiva(
    p_equipamento_id INTEGER,
    p_descricao TEXT,
    p_custo NUMERIC(10,2)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_nome_equipamento VARCHAR(100);
BEGIN
    IF p_custo IS NULL OR p_custo < 0 THEN
        RAISE EXCEPTION 'O custo da manutenção não pode ser negativo.';
    END IF;

    SELECT nome
      INTO v_nome_equipamento
      FROM equipamento
     WHERE idequipamento = p_equipamento_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Equipamento ID % não encontrado.', p_equipamento_id;
    END IF;

    -- Registra a ocorrência na tabela de manutenção
    INSERT INTO manutencao (
        equipamento_id,
        tipo,
        data_manutencao,
        descricao,
        custo
    ) VALUES (
        p_equipamento_id,
        'CORRETIVA',
        CURRENT_DATE,
        p_descricao,
        p_custo
    );

    -- Atualiza o status operacional do equipamento
    UPDATE equipamento
       SET status = 'EM_MANUTENCAO'
     WHERE idequipamento = p_equipamento_id;

    RAISE NOTICE 'Manutenção corretiva registrada e equipamento "%" colocado EM_MANUTENCAO.', v_nome_equipamento;
END;
$$;

-- 4. Procedure: Concluir manutenção e liberar equipamento para uso
-- Uso: CALL sp_liberar_equipamento_manutencao(1);

CREATE OR REPLACE PROCEDURE sp_liberar_equipamento_manutencao(
    p_equipamento_id INTEGER
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status_atual VARCHAR(20);
BEGIN
    SELECT status
      INTO v_status_atual
      FROM equipamento
     WHERE idequipamento = p_equipamento_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Equipamento ID % não encontrado.', p_equipamento_id;
    END IF;

    IF v_status_atual = 'ATIVO' THEN
        RAISE EXCEPTION 'O equipamento ID % já está ATIVO.', p_equipamento_id;
    END IF;

    UPDATE equipamento
       SET status = 'ATIVO'
     WHERE idequipamento = p_equipamento_id;

    RAISE NOTICE 'Equipamento ID % liberado e definido como ATIVO.', p_equipamento_id;
END;
$$;

-- 5. Procedure: Atualizar em lote mensalidades vencidas para 'ATRASADO'
-- Rotina diária (job) para marcar cobranças 'PENDENTE' com data_vencimento ultrapassada.
-- Uso: CALL sp_processar_inadimplencia_diaria();

CREATE OR REPLACE PROCEDURE sp_processar_inadimplencia_diaria()
LANGUAGE plpgsql
AS $$
DECLARE
    v_qtd_atualizada INTEGER;
BEGIN
    UPDATE pagamento
       SET status = 'ATRASADO'
     WHERE status = 'PENDENTE'
       AND data_vencimento < CURRENT_DATE;

    GET DIAGNOSTICS v_qtd_atualizada = ROW_COUNT;

    RAISE NOTICE 'Processamento concluído: % cobrança(s) marcada(s) como ATRASADO.', v_qtd_atualizada;
END;
$$;