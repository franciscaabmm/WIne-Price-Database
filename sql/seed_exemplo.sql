-- Dados de exemplo OPCIONAIS (avaliações e sentimento), para testar as tabelas
-- que o Excel não preenche. Correr DEPOIS de importar o Excel:
--   mysql -u root -p vinhos < sql/seed_exemplo.sql

INSERT IGNORE INTO fontes (nome, tipo, url_base, pais) VALUES
    ('Vivino', 'critico_publico', 'https://www.vivino.com', 'Global');

-- Exemplo ligado ao primeiro produto importado
INSERT INTO avaliacoes (produto_id, fonte_id, texto, pontuacao_original, data)
SELECT p.id, f.id, 'Excelente equilíbrio entre fruta e taninos, final longo.', 4.6, CURRENT_DATE
FROM produtos p, fontes f
WHERE f.nome = 'Vivino'
ORDER BY p.id
LIMIT 1;

INSERT INTO sentimento_topicos (avaliacao_id, topico, score_sentimento)
VALUES
    (LAST_INSERT_ID(), 'fruta', 0.850),
    (LAST_INSERT_ID(), 'preco', 0.200);
