-- ============================================================
-- SCHEMA: Base de Dados de Vinhos (Preços, Avaliações, Sentimento)
-- Motor: MySQL 8.0.13+
-- Uso:   mysql -u root -p < sql/schema.sql
-- ============================================================

CREATE DATABASE IF NOT EXISTS vinhos
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;
USE vinhos;

SET FOREIGN_KEY_CHECKS = 0;

DROP TABLE IF EXISTS sentimento_topicos;
DROP TABLE IF EXISTS avaliacoes;
DROP TABLE IF EXISTS precos;
DROP TABLE IF EXISTS mapeamento_nomes;
DROP TABLE IF EXISTS taxas_cambio;
DROP TABLE IF EXISTS produtos;
DROP TABLE IF EXISTS fontes;
DROP TABLE IF EXISTS marcas;

SET FOREIGN_KEY_CHECKS = 1;


-- ============================================================
-- MARCAS
-- ============================================================
CREATE TABLE marcas (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    nome            VARCHAR(150) NOT NULL UNIQUE,
    pais_origem     VARCHAR(100),
    criada_em       TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;


-- ============================================================
-- FONTES  (lojas, publicações, críticos, etc.)
-- ============================================================
CREATE TABLE fontes (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    nome            VARCHAR(150) NOT NULL UNIQUE,
    tipo            VARCHAR(50),        -- ex: 'loja_online', 'critico', 'publicacao'
    url_base        VARCHAR(255),
    pais            VARCHAR(100),
    criada_em       TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;


-- ============================================================
-- PRODUTOS
-- ============================================================
CREATE TABLE produtos (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    marca_id        INT NOT NULL,
    nome_canonico   VARCHAR(255) NOT NULL,
    tipo_vinho      VARCHAR(50),        -- ex: 'Porto Tawny', 'Tinto', 'Vintage'
    regiao          VARCHAR(150),
    colecao         VARCHAR(100),       -- ex: 'Quintas', 'Originais', 'S/ CLASSE'
    quinta_origem   VARCHAR(150),
    ano_colheita    INT,
    criado_em       TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,

    UNIQUE KEY uq_produto_nome_ano (nome_canonico, ano_colheita),
    CONSTRAINT fk_produtos_marca FOREIGN KEY (marca_id) REFERENCES marcas(id) ON DELETE RESTRICT,
    CONSTRAINT chk_ano_colheita CHECK (ano_colheita BETWEEN 1800 AND 2100)
) ENGINE=InnoDB;

CREATE INDEX idx_produtos_marca ON produtos(marca_id);
CREATE INDEX idx_produtos_regiao ON produtos(regiao);
CREATE INDEX idx_produtos_colecao ON produtos(colecao);


-- ============================================================
-- MAPEAMENTO_NOMES  (variantes de nome do mesmo produto)
-- ============================================================
CREATE TABLE mapeamento_nomes (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    produto_id      INT NOT NULL,
    nome_variante   VARCHAR(255) NOT NULL UNIQUE,
    fonte_origem    VARCHAR(150),       -- opcional: onde surgiu essa variante

    CONSTRAINT fk_mapeamento_produto FOREIGN KEY (produto_id) REFERENCES produtos(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE INDEX idx_mapeamento_produto ON mapeamento_nomes(produto_id);


-- ============================================================
-- TAXAS_CAMBIO
-- ============================================================
CREATE TABLE taxas_cambio (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    moeda_origem    CHAR(3) NOT NULL,   -- ISO 4217, ex: 'USD'
    moeda_destino   CHAR(3) NOT NULL,   -- ex: 'EUR'
    taxa            DECIMAL(12, 6) NOT NULL,
    data_referencia DATE NOT NULL,

    UNIQUE KEY uq_taxa_par_data (moeda_origem, moeda_destino, data_referencia),
    CONSTRAINT chk_taxa_positiva CHECK (taxa > 0)
) ENGINE=InnoDB;

CREATE INDEX idx_taxas_data ON taxas_cambio(data_referencia);


-- ============================================================
-- PRECOS
-- ============================================================
CREATE TABLE precos (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    produto_id      INT NOT NULL,
    fonte_id        INT NOT NULL,
    taxa_cambio_id  INT,
    preco           DECIMAL(10, 2) NOT NULL,
    moeda           CHAR(3) NOT NULL,
    formato         VARCHAR(20),        -- ex: '75cl', '1.5L'
    data_recolha    DATE NOT NULL DEFAULT (CURRENT_DATE),

    -- Evita registar duas vezes o mesmo preço (produto + loja + formato + dia)
    UNIQUE KEY uq_preco_dia (produto_id, fonte_id, formato, data_recolha),
    CONSTRAINT fk_precos_produto FOREIGN KEY (produto_id) REFERENCES produtos(id) ON DELETE CASCADE,
    CONSTRAINT fk_precos_fonte FOREIGN KEY (fonte_id) REFERENCES fontes(id) ON DELETE RESTRICT,
    CONSTRAINT fk_precos_taxa FOREIGN KEY (taxa_cambio_id) REFERENCES taxas_cambio(id) ON DELETE SET NULL,
    CONSTRAINT chk_preco_positivo CHECK (preco >= 0)
) ENGINE=InnoDB;

CREATE INDEX idx_precos_produto ON precos(produto_id);
CREATE INDEX idx_precos_fonte ON precos(fonte_id);
CREATE INDEX idx_precos_data ON precos(data_recolha);


-- ============================================================
-- AVALIACOES
-- ============================================================
CREATE TABLE avaliacoes (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    produto_id          INT NOT NULL,
    fonte_id            INT NOT NULL,
    texto               TEXT,
    pontuacao_original  DECIMAL(4, 1),
    data                DATE NOT NULL DEFAULT (CURRENT_DATE),

    CONSTRAINT fk_avaliacoes_produto FOREIGN KEY (produto_id) REFERENCES produtos(id) ON DELETE CASCADE,
    CONSTRAINT fk_avaliacoes_fonte FOREIGN KEY (fonte_id) REFERENCES fontes(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE INDEX idx_avaliacoes_produto ON avaliacoes(produto_id);
CREATE INDEX idx_avaliacoes_fonte ON avaliacoes(fonte_id);
CREATE INDEX idx_avaliacoes_data ON avaliacoes(data);


-- ============================================================
-- SENTIMENTO_TOPICOS
-- ============================================================
CREATE TABLE sentimento_topicos (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    avaliacao_id        INT NOT NULL,
    topico              VARCHAR(100) NOT NULL,   -- ex: 'fruta', 'acidez', 'preco'
    score_sentimento    DECIMAL(4, 3) NOT NULL,

    CONSTRAINT fk_sentimento_avaliacao FOREIGN KEY (avaliacao_id) REFERENCES avaliacoes(id) ON DELETE CASCADE,
    CONSTRAINT chk_score_sentimento CHECK (score_sentimento BETWEEN -1 AND 1)
) ENGINE=InnoDB;

CREATE INDEX idx_sentimento_avaliacao ON sentimento_topicos(avaliacao_id);
CREATE INDEX idx_sentimento_topico ON sentimento_topicos(topico);
