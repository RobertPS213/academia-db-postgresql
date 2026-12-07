-- ----------------------------------------------------------------------------
-- 1. MÓDULO FINANCEIRO (pagamento)
-- ----------------------------------------------------------------------------

-- Índice Composto para controle de catraca (fn_aluno_apto_acesso) e histórico do aluno
CREATE INDEX IF NOT EXISTS idx_pagamento_aluno_status
    ON pagamento (aluno_id, status);

-- Índice Parcial (Partial Index): indexa APENAS cobranças em aberto.
CREATE INDEX IF NOT EXISTS idx_pagamento_inadimplencia_parcial
    ON pagamento (data_vencimento, aluno_id)
    WHERE status IN ('ATRASADO', 'PENDENTE');

-- Índice de Cobertura (Covering Index) para relatórios de faturamento mensal/anual
CREATE INDEX IF NOT EXISTS idx_pagamento_faturamento_data
    ON pagamento (data_pagamento)
    INCLUDE (valor_pago, plano_id, forma_pagamento_id)
    WHERE status = 'PAGO';

-- Índices para FKs de dimensões financeiras (JOINs em dashboards)
CREATE INDEX IF NOT EXISTS idx_pagamento_plano_id
    ON pagamento (plano_id);

CREATE INDEX IF NOT EXISTS idx_pagamento_forma_pagamento_id
    ON pagamento (forma_pagamento_id);


-- ----------------------------------------------------------------------------
-- 2. MÓDULO DE TREINOS E PRESCRIÇÃO (ficha_treino & ficha_treino_exercicio)
-- ----------------------------------------------------------------------------

-- Índice Parcial para localizar rapidamente a ficha ativa de um aluno
CREATE INDEX IF NOT EXISTS idx_ficha_treino_aluno_ativa
    ON ficha_treino (aluno_id, data_fim)
    WHERE ativa = TRUE;

-- Índice para relatórios de produtividade e responsabilidade por instrutor
CREATE INDEX IF NOT EXISTS idx_ficha_treino_funcionario_id
    ON ficha_treino (funcionario_id);

-- Índice Composto para montagem ordenada do espelho de treino (vw_ficha_treino_completa)
CREATE INDEX IF NOT EXISTS idx_ficha_exercicio_ficha_ordem
    ON ficha_treino_exercicio (ficha_treino_id, ordem);

-- Índice para ranking de exercícios mais prescritos
CREATE INDEX IF NOT EXISTS idx_ficha_exercicio_exercicio_id
    ON ficha_treino_exercicio (exercicio_id);


-- ----------------------------------------------------------------------------
-- 3. MÓDULO DE AVALIAÇÃO FÍSICA (avaliacao_fisica)
-- ----------------------------------------------------------------------------

-- Índice Composto ordenado (DESC) para recuperar a última avaliação e a linha
CREATE INDEX IF NOT EXISTS idx_avaliacao_fisica_aluno_data
    ON avaliacao_fisica (aluno_id, data_avaliacao DESC);

-- Índice para produtividade dos avaliadores
CREATE INDEX IF NOT EXISTS idx_avaliacao_fisica_funcionario_id
    ON avaliacao_fisica (funcionario_id);


-- ----------------------------------------------------------------------------
-- 4. MÓDULO DE EQUIPAMENTOS E MANUTENÇÃO (equipamento & manutencao)
-- ----------------------------------------------------------------------------

-- Índice Composto ordenado (DESC) para histórico de manutenção e uso com
CREATE INDEX IF NOT EXISTS idx_manutencao_equipamento_data
    ON manutencao (equipamento_id, data_manutencao DESC);

-- Índice para comparativo de custos Preventiva vs. Corretiva
CREATE INDEX IF NOT EXISTS idx_manutencao_tipo
    ON manutencao (tipo);

-- Índice Parcial para monitorar aparelhos indisponíveis no salão
CREATE INDEX IF NOT EXISTS idx_equipamento_indisponivel
    ON equipamento (status)
    WHERE status IN ('EM_MANUTENCAO', 'INATIVO');


-- ----------------------------------------------------------------------------
-- 5. MÓDULO DE ALUNOS E EQUIPE (aluno & funcionario)
-- ----------------------------------------------------------------------------

-- Índice para filtros de retenção e validação de acesso por status da matrícula
CREATE INDEX IF NOT EXISTS idx_aluno_status_matricula
    ON aluno (status_matricula);

-- Índice funcional para consulta rápida de aniversariantes do mês
CREATE INDEX IF NOT EXISTS idx_aluno_mes_nascimento
    ON aluno (EXTRACT(MONTH FROM data_nascimento))
    WHERE status_matricula = 'ATIVA';

-- Índice para cruzamento de folha salarial e equipe ativa por cargo
CREATE INDEX IF NOT EXISTS idx_funcionario_cargo_ativo
    ON funcionario (cargo_id)
    WHERE ativo = TRUE;

-- Índice para auditoria financeira por pagamento
CREATE INDEX IF NOT EXISTS idx_log_auditoria_pagamento_id
    ON log_auditoria_pagamento (pagamento_id, data_alteracao DESC);