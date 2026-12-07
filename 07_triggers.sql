-- ----------------------------------------------------------------------------
-- 1. TRIGGER DE CÁLCULO BIOMÉTRICO AUTOMÁTICO (avaliacao_fisica)
-- Calcula automaticamente o IMC e a massa magra (kg) antes de inserir ou atualizar,
-- evitando divergência manual nos dados da avaliação física.
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_trg_calcular_composicao_corporal()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    -- Calcula IMC automaticamente caso peso e altura estejam preenchidos
    IF NEW.peso_kg IS NOT NULL AND NEW.altura_m IS NOT NULL AND NEW.altura_m > 0 THEN
        NEW.imc := ROUND(NEW.peso_kg / (NEW.altura_m * NEW.altura_m), 2);
    END IF;

    -- Calcula massa magra automaticamente caso peso e percentual de gordura estejam preenchidos
    IF NEW.peso_kg IS NOT NULL AND NEW.percentual_gordura IS NOT NULL THEN
        NEW.massa_magra_kg := ROUND(NEW.peso_kg * (1 - (NEW.percentual_gordura / 100.0)), 2);
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_avaliacao_fisica_composicao ON avaliacao_fisica;
CREATE TRIGGER trg_avaliacao_fisica_composicao
    BEFORE INSERT OR UPDATE OF peso_kg, altura_m, percentual_gordura
    ON avaliacao_fisica
    FOR EACH ROW
    EXECUTE FUNCTION fn_trg_calcular_composicao_corporal();

-- ----------------------------------------------------------------------------
-- 2. TRIGGER DE COMPLIANCE PROFISSIONAL (ficha_treino & avaliacao_fisica)
-- Impede a nível de banco de dados que um funcionário inativo ou sem CREF
-- prescreva treinos ou realize avaliações físicas (mesmo via INSERT direto).
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_trg_validar_profissional_cref()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_ativo BOOLEAN;
    v_cref VARCHAR(20);
    v_nome VARCHAR(150);
BEGIN
    SELECT nome, ativo, cref
      INTO v_nome, v_ativo, v_cref
      FROM funcionario
     WHERE idfuncionario = NEW.funcionario_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Funcionário ID % não encontrado.', NEW.funcionario_id;
    END IF;

    IF v_ativo = FALSE THEN
        RAISE EXCEPTION 'Operação bloqueada: o colaborador "%" (ID %) está INATIVO.', v_nome, NEW.funcionario_id;
    END IF;

    IF v_cref IS NULL OR TRIM(v_cref) = '' THEN
        RAISE EXCEPTION 'Operação bloqueada: o colaborador "%" (ID %) não possui registro no CREF.', v_nome, NEW.funcionario_id;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ficha_treino_validar_cref ON ficha_treino;
CREATE TRIGGER trg_ficha_treino_validar_cref
    BEFORE INSERT OR UPDATE OF funcionario_id
    ON ficha_treino
    FOR EACH ROW
    EXECUTE FUNCTION fn_trg_validar_profissional_cref();

DROP TRIGGER IF EXISTS trg_avaliacao_fisica_validar_cref ON avaliacao_fisica;
CREATE TRIGGER trg_avaliacao_fisica_validar_cref
    BEFORE INSERT OR UPDATE OF funcionario_id
    ON avaliacao_fisica
    FOR EACH ROW
    EXECUTE FUNCTION fn_trg_validar_profissional_cref();

-- ----------------------------------------------------------------------------
-- 3. TRIGGER DE AUDITORIA FINANCEIRA (pagamento -> log_auditoria_pagamento)
-- Registra automaticamente qualquer alteração de valor ou status em pagamentos
-- (ex: baixa de mensalidade, estorno, alteração de vencimento).
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS log_auditoria_pagamento (
    idlog SERIAL PRIMARY KEY,
    pagamento_id INTEGER NOT NULL,
    aluno_id INTEGER NOT NULL,
    acao VARCHAR(20) NOT NULL,
    status_anterior VARCHAR(20),
    status_novo VARCHAR(20),
    valor_anterior NUMERIC(10,2),
    valor_novo NUMERIC(10,2),
    usuario_db VARCHAR(100) DEFAULT CURRENT_USER,
    data_alteracao TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE OR REPLACE FUNCTION fn_trg_auditar_pagamento()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
        -- Só grava log se houve mudança real em status, valor_pago ou data_vencimento
        IF OLD.status IS DISTINCT FROM NEW.status
           OR OLD.valor_pago IS DISTINCT FROM NEW.valor_pago
           OR OLD.data_vencimento IS DISTINCT FROM NEW.data_vencimento THEN

            INSERT INTO log_auditoria_pagamento (
                pagamento_id,
                aluno_id,
                acao,
                status_anterior,
                status_novo,
                valor_anterior,
                valor_novo
            ) VALUES (
                NEW.idpagamento,
                NEW.aluno_id,
                'UPDATE',
                OLD.status,
                NEW.status,
                OLD.valor_pago,
                NEW.valor_pago
            );
        END IF;
        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO log_auditoria_pagamento (
            pagamento_id,
            aluno_id,
            acao,
            status_anterior,
            status_novo,
            valor_anterior,
            valor_novo
        ) VALUES (
            OLD.idpagamento,
            OLD.aluno_id,
            'DELETE',
            OLD.status,
            NULL,
            OLD.valor_pago,
            NULL
        );
        RETURN OLD;
    END IF;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_pagamento_auditoria ON pagamento;
CREATE TRIGGER trg_pagamento_auditoria
    AFTER UPDATE OR DELETE
    ON pagamento
    FOR EACH ROW
    EXECUTE FUNCTION fn_trg_auditar_pagamento();

-- ----------------------------------------------------------------------------
-- 4. TRIGGER DE BLOQUEIO DE EQUIPAMENTO INDISPONÍVEL (ficha_treino_exercicio)
-- Impede prescrever um exercício vinculado a um equipamento que esteja
-- 'INATIVO' (baixado/descartado), emitindo alerta caso esteja 'EM_MANUTENCAO'.
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_trg_validar_equipamento_exercicio()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_equipamento_id INTEGER;
    v_nome_equipamento VARCHAR(100);
    v_status_equipamento VARCHAR(20);
BEGIN
    SELECT e.equipamento_id, eq.nome, eq.status
      INTO v_equipamento_id, v_nome_equipamento, v_status_equipamento
      FROM exercicio AS e
      LEFT JOIN equipamento AS eq ON e.equipamento_id = eq.idequipamento
     WHERE e.idexercicio = NEW.exercicio_id;

    -- Se o exercício utiliza um equipamento cadastrado, valida seu status
    IF v_equipamento_id IS NOT NULL THEN
        IF v_status_equipamento = 'INATIVO' THEN
            RAISE EXCEPTION 'Não é possível prescrever este exercício: o equipamento "%" está INATIVO.', v_nome_equipamento;
        ELSIF v_status_equipamento = 'EM_MANUTENCAO' THEN
            RAISE NOTICE 'Aviso: o equipamento "%" encontra-se EM_MANUTENCAO no momento.', v_nome_equipamento;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ficha_exercicio_validar_equipamento ON ficha_treino_exercicio;
CREATE TRIGGER trg_ficha_exercicio_validar_equipamento
    BEFORE INSERT OR UPDATE OF exercicio_id
    ON ficha_treino_exercicio
    FOR EACH ROW
    EXECUTE FUNCTION fn_trg_validar_equipamento_exercicio();