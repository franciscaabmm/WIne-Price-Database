USE vinhos;

-- 1. Preço médio por loja e formato
SELECT f.nome AS loja, p.formato,
       COUNT(*) AS n_precos,
       ROUND(AVG(p.preco), 2) AS preco_medio
FROM precos p
JOIN fontes f ON f.id = p.fonte_id
GROUP BY f.nome, p.formato
ORDER BY f.nome, p.formato;

-- 2. Os 10 vinhos mais baratos (garrafa 75cl)
SELECT m.nome AS marca, pr.nome_canonico AS vinho, f.nome AS loja, p.preco
FROM precos p
JOIN produtos pr ON pr.id = p.produto_id
JOIN marcas m    ON m.id  = pr.marca_id
JOIN fontes f    ON f.id  = p.fonte_id
WHERE p.formato = '75cl'
ORDER BY p.preco ASC
LIMIT 10;

-- 3. Nº de vinhos por marca e quantos têm pelo menos um preço
SELECT m.nome AS marca,
       COUNT(DISTINCT pr.id)  AS n_vinhos,
       COUNT(DISTINCT p.produto_id) AS n_com_preco
FROM marcas m
JOIN produtos pr ON pr.marca_id = m.id
LEFT JOIN precos p ON p.produto_id = pr.id
GROUP BY m.nome
ORDER BY n_vinhos DESC;

-- 4. Vinhos presentes em mais do que uma loja (75cl)
SELECT pr.nome_canonico AS vinho,
       COUNT(DISTINCT p.fonte_id) AS n_lojas,
       MIN(p.preco) AS preco_min,
       MAX(p.preco) AS preco_max
FROM precos p
JOIN produtos pr ON pr.id = p.produto_id
WHERE p.formato = '75cl'
GROUP BY pr.id, pr.nome_canonico
HAVING n_lojas > 1
ORDER BY n_lojas DESC, preco_max - preco_min DESC;

-- 5. Preço médio por coleção
SELECT pr.colecao, COUNT(*) AS n_precos, ROUND(AVG(p.preco), 2) AS preco_medio
FROM precos p
JOIN produtos pr ON pr.id = p.produto_id
WHERE p.formato = '75cl'
GROUP BY pr.colecao
ORDER BY preco_medio DESC;
