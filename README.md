# Wine Price Database

Base de dados relacional em MySQL para comparar preços de vinhos em diferentes lojas, com estrutura preparada para avaliações e análise de sentimento. Inclui o schema, o ERD e um script Python que importa os dados de um ficheiro Excel.

> Projeto desenvolvido para preparação de uma entrevista.

## Contexto

O ponto de partida é uma folha Excel com 52 vinhos de 12 marcas e os respetivos preços em três cadeias de supermercados (Continente, Auchan e Pingo Doce). O objetivo foi transformar essa folha plana num modelo de dados normalizado, que permita consultas (comparação de preços por loja, formato, coleção, etc.) e que cresça para incluir novas fontes, moedas e avaliações.

## Modelo de dados

```mermaid
erDiagram
    MARCAS ||--o{ PRODUTOS : tem
    PRODUTOS ||--o{ PRECOS : tem
    PRODUTOS ||--o{ AVALIACOES : recebe
    PRODUTOS ||--o{ MAPEAMENTO_NOMES : variantes
    FONTES ||--o{ PRECOS : reporta
    FONTES ||--o{ AVALIACOES : publica
    AVALIACOES ||--o{ SENTIMENTO_TOPICOS : gera
    TAXAS_CAMBIO ||--o{ PRECOS : converte

    MARCAS {
        int id PK
        string nome UK
        string pais_origem
    }
    FONTES {
        int id PK
        string nome UK
        string tipo
        string url_base
        string pais
    }
    PRODUTOS {
        int id PK
        int marca_id FK
        string nome_canonico
        string tipo_vinho
        string regiao
        string colecao
        string quinta_origem
        int ano_colheita
    }
    PRECOS {
        int id PK
        int produto_id FK
        int fonte_id FK
        int taxa_cambio_id FK
        decimal preco
        string moeda
        string formato
        date data_recolha
    }
    MAPEAMENTO_NOMES {
        int id PK
        int produto_id FK
        string nome_variante UK
        string fonte_origem
    }
    TAXAS_CAMBIO {
        int id PK
        string moeda_origem
        string moeda_destino
        decimal taxa
        date data_referencia
    }
    AVALIACOES {
        int id PK
        int produto_id FK
        int fonte_id FK
        text texto
        decimal pontuacao_original
        date data
    }
    SENTIMENTO_TOPICOS {
        int id PK
        int avaliacao_id FK
        string topico
        decimal score_sentimento
    }
```

(O mesmo diagrama está em [`docs/erd.mmd`](docs/erd.mmd).)

### Decisões de modelação

- **`precos` separado de `produtos`**: um vinho tem vários preços (uma linha por loja, formato e data). Isto evita colunas repetidas como no Excel e permite guardar histórico de preços.
- **`formato` em `precos`**, não em `produtos`: o mesmo vinho aparece em 75cl e 1.5L (neste caso, só no Continente). Foi assumido que o formato afeta o preço e não a identidade do vinho. Se o formato passasse a ter características próprias (ex.: código de barras), seria melhor uma tabela `formatos`.
- **`fontes`** é genérica (lojas, críticos, publicações), pelo que serve tanto para preços como para avaliações.
- **`mapeamento_nomes`** guarda variantes do nome do mesmo produto entre fontes, o que é essencial para cruzar dados de lojas diferentes que escrevem os nomes de forma distinta.
- **`taxas_cambio`** e `precos.taxa_cambio_id` permitem guardar preços em moedas diferentes e normalizá-los para EUR.
- **`sentimento_topicos`** guarda o sentimento por tópico (fruta, acidez, preço...) de cada avaliação, com score entre -1 e 1.
- **Integridade**: chaves estrangeiras, `CHECK` (preço ≥ 0, ano entre 1800 e 2100, score entre -1 e 1), e uma restrição `UNIQUE` para não registar o mesmo preço duas vezes no mesmo dia.

## Estrutura do repositório

```
wine-price-database/
├── README.md
├── requirements.txt
├── .env.example
├── .gitignore
├── data/
│   └── Symington.xlsx
├── sql/
│   ├── schema.sql            # cria a BD e as tabelas
│   ├── seed_exemplo.sql      # dados de exemplo opcionais (avaliações/sentimento)
│   └── queries_exemplo.sql   # consultas de análise
├── src/
│   └── importar_symington.py
└── docs/
    └── erd.mmd
```

## Como correr

**Pré-requisitos:** Python 3.9+ e MySQL 8.0.13+.

1. Instalar as dependências:
   ```bash
   pip install -r requirements.txt
   ```
2. Criar a base de dados e as tabelas:
   ```bash
   mysql -u root -p < sql/schema.sql
   ```
3. Configurar a ligação: copiar `.env.example` para `.env` e preencher a password.
   ```bash
   cp .env.example .env      # Windows: copy .env.example .env
   ```
4. Importar o Excel:
   ```bash
   python src/importar_symington.py
   ```
   Para repetir a importação, usar `--reset` (esvazia as tabelas primeiro):
   ```bash
   python src/importar_symington.py --reset
   ```
5. (Opcional) Dados de exemplo para avaliações e sentimento, e consultas:
   ```bash
   mysql -u root -p vinhos < sql/seed_exemplo.sql
   mysql -u root -p vinhos < sql/queries_exemplo.sql
   ```

## Como o Excel é tratado

| Coluna do Excel | Destino |
|---|---|
| Vinho | `produtos.nome_canonico` |
| Região | `produtos.regiao` |
| Coleção | `produtos.colecao` |
| Marca | `marcas.nome` |
| Continente 75 cl / 1.5 lt | `precos` (fonte Continente, formato `75cl` / `1.5L`) |
| Auchan 75 cl | `precos` (fonte Auchan, formato `75cl`) |
| Pingo Doce 75 cl | `precos` (fonte Pingo Doce, formato `75cl`) |

As colunas `Retalhistas` e `Nº Retalhistas` são derivadas dos preços e por isso não são importadas: podem ser calculadas com uma query.

### Regras de limpeza

- `NÃO VENDE` e células vazias não geram registo de preço.
- Textos como `5.99$` são convertidos para o número `5.99`.
- Preços marcados como `indisponível` (ex.: `21.99$ indisponível`) são **ignorados** e listados no fim da execução, porque o produto está listado mas sem stock.
- Espaços a mais nos nomes são removidos (por exemplo, `Pequeno Dilema `).
- A importação corre numa só transação: se algo falhar, nada fica gravado a meio.

## Resultado da importação

Com o Excel incluído: **12 marcas, 52 produtos, 3 fontes** e **33 preços** (34 valores com preço no Excel, menos 1 marcado como indisponível).

## Exemplos de consultas

Preço médio por loja e formato:

```sql
SELECT f.nome AS loja, p.formato,
       COUNT(*) AS n_precos,
       ROUND(AVG(p.preco), 2) AS preco_medio
FROM precos p
JOIN fontes f ON f.id = p.fonte_id
GROUP BY f.nome, p.formato
ORDER BY f.nome, p.formato;
```

Mais consultas (mais baratos, vinhos em várias lojas, preço por coleção) em [`sql/queries_exemplo.sql`](sql/queries_exemplo.sql).

## Limitações e pressupostos

- Os preços do Excel vêm com o símbolo `$`; foram assumidos como **euros**, por serem lojas portuguesas.
- O Excel não tem data de recolha, por isso `data_recolha` assume a data de importação.
- Cada linha do Excel é tratada como um produto distinto. Não há deteção automática de duplicados entre variantes de nome.
- `tipo_vinho`, `quinta_origem` e `ano_colheita` ficam vazios, por não existirem no Excel.
- A importação não é incremental: ou corre numa BD vazia ou com `--reset`.

## Próximos passos

- Recolha automática de preços (scraping ou APIs) com histórico por data.
- Preencher `avaliacoes` a partir de fontes como Vivino ou Wine-Searcher.
- Análise de sentimento por tópico sobre o texto das avaliações, a gravar em `sentimento_topicos`.
- Normalização de nomes com `mapeamento_nomes` para cruzar produtos entre lojas.
- Importação incremental (upsert) em vez de esvaziar a base de dados.
