"""
Importa o ficheiro Symington.xlsx para a base de dados MySQL 'vinhos'.

Uso:
    python src/importar_symington.py              # importa (falha se a BD já tiver produtos)
    python src/importar_symington.py --reset      # esvazia as tabelas e importa de novo
    python src/importar_symington.py --excel outro.xlsx

Configuração (variáveis de ambiente ou ficheiro .env, ver .env.example):
    DB_HOST, DB_USER, DB_PASSWORD, DB_NAME, EXCEL_PATH

Pré-requisito: ter corrido sql/schema.sql.
"""

import argparse
import os
import re
import sys

import mysql.connector
import openpyxl

try:
    from dotenv import load_dotenv
    load_dotenv()
except ImportError:  # python-dotenv é opcional
    pass

# Colunas de preço no Excel -> (loja, formato da garrafa)
COLUNAS_PRECO = {
    "Continente 75 cl": ("Continente", "75cl"),
    "1.5 lt": ("Continente", "1.5L"),
    "Auchan 75 cl": ("Auchan", "75cl"),
    "Pingo Doce 75 cl": ("Pingo Doce", "75cl"),
}

COLUNAS_PRODUTO = ["Vinho", "Região", "Coleção", "Marca"]

# Ordem importa: filhas primeiro, por causa das chaves estrangeiras
TABELAS_A_ESVAZIAR = [
    "sentimento_topicos", "avaliacoes", "precos",
    "mapeamento_nomes", "taxas_cambio", "produtos", "fontes", "marcas",
]


def get_db_config():
    return {
        "host": os.getenv("DB_HOST", "localhost"),
        "user": os.getenv("DB_USER", "root"),
        "password": os.getenv("DB_PASSWORD", ""),
        "database": os.getenv("DB_NAME", "vinhos"),
    }


def limpar_preco(valor):
    """
    Converte texto do Excel num preço numérico.
        '5.99$'               -> 5.99
        '21.99$ indisponível' -> None  (listado mas sem stock)
        'NÃO VENDE' / vazio   -> None
    """
    if valor is None:
        return None
    if isinstance(valor, (int, float)):
        return float(valor)

    texto = str(valor).strip()
    if texto == "" or "NÃO VENDE" in texto.upper():
        return None
    if "INDISPON" in texto.upper():
        return None

    match = re.search(r"\d+(?:[.,]\d+)?", texto)
    if not match:
        return None
    return float(match.group().replace(",", "."))


def texto_ou_none(valor):
    """Devolve o texto sem espaços nas pontas, ou None se vazio."""
    if valor is None:
        return None
    texto = str(valor).strip()
    return texto or None


def verificar_cabecalho(cabecalho):
    esperadas = COLUNAS_PRODUTO + list(COLUNAS_PRECO)
    em_falta = [c for c in esperadas if c not in cabecalho]
    if em_falta:
        sys.exit(f"Erro: colunas em falta no Excel: {em_falta}")


def preparar_bd(cur, conn, reset):
    if reset:
        cur.execute("SET FOREIGN_KEY_CHECKS = 0")
        for tabela in TABELAS_A_ESVAZIAR:
            cur.execute(f"TRUNCATE TABLE {tabela}")
        cur.execute("SET FOREIGN_KEY_CHECKS = 1")
        conn.commit()
        print("Tabelas esvaziadas (--reset).")
        return

    cur.execute("SELECT COUNT(*) FROM produtos")
    if cur.fetchone()[0] > 0:
        sys.exit(
            "A base de dados já tem produtos. Para evitar duplicados, "
            "corre com --reset para a esvaziar e importar de novo."
        )


def main():
    parser = argparse.ArgumentParser(description="Importa Symington.xlsx para MySQL.")
    parser.add_argument("--excel", default=os.getenv("EXCEL_PATH", "data/Symington.xlsx"),
                        help="Caminho do ficheiro Excel (default: data/Symington.xlsx)")
    parser.add_argument("--reset", action="store_true",
                        help="Esvazia todas as tabelas antes de importar")
    args = parser.parse_args()

    if not os.path.exists(args.excel):
        sys.exit(f"Erro: ficheiro não encontrado: {args.excel}")

    wb = openpyxl.load_workbook(args.excel, data_only=True)
    ws = wb.active
    cabecalho = [c.value for c in ws[1]]
    verificar_cabecalho(cabecalho)
    idx = {nome: i for i, nome in enumerate(cabecalho) if nome}

    conn = mysql.connector.connect(**get_db_config())
    cur = conn.cursor()

    try:
        preparar_bd(cur, conn, args.reset)

        # Lojas usadas nas colunas de preço
        fontes_ids = {}
        for nome_fonte in {fonte for fonte, _ in COLUNAS_PRECO.values()}:
            cur.execute(
                "INSERT INTO fontes (nome, tipo, pais) VALUES (%s, %s, %s)",
                (nome_fonte, "loja_online", "Portugal"),
            )
            fontes_ids[nome_fonte] = cur.lastrowid

        marcas_ids = {}
        total_produtos = 0
        total_precos = 0
        ignorados = []   # preços com texto não reconhecido, para avisar no fim

        for n_linha, linha in enumerate(ws.iter_rows(min_row=2, values_only=True), start=2):
            vinho = texto_ou_none(linha[idx["Vinho"]])
            if not vinho:
                continue

            regiao = texto_ou_none(linha[idx["Região"]])
            colecao = texto_ou_none(linha[idx["Coleção"]])
            marca = texto_ou_none(linha[idx["Marca"]]) or "Desconhecida"

            # Marca (cria se ainda não existir)
            if marca not in marcas_ids:
                cur.execute("INSERT INTO marcas (nome) VALUES (%s)", (marca,))
                marcas_ids[marca] = cur.lastrowid

            # Produto
            cur.execute(
                """INSERT INTO produtos (marca_id, nome_canonico, regiao, colecao)
                   VALUES (%s, %s, %s, %s)""",
                (marcas_ids[marca], vinho, regiao, colecao),
            )
            produto_id = cur.lastrowid
            total_produtos += 1

            # Preços (uma linha por loja/formato)
            for col_nome, (fonte_nome, formato) in COLUNAS_PRECO.items():
                bruto = linha[idx[col_nome]]
                preco = limpar_preco(bruto)
                if preco is None:
                    texto = texto_ou_none(bruto)
                    if texto and "NÃO VENDE" not in texto.upper():
                        ignorados.append((n_linha, vinho, col_nome, texto))
                    continue

                cur.execute(
                    """INSERT INTO precos (produto_id, fonte_id, preco, moeda, formato)
                       VALUES (%s, %s, %s, %s, %s)""",
                    (produto_id, fontes_ids[fonte_nome], preco, "EUR", formato),
                )
                total_precos += 1

        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        cur.close()
        conn.close()

    print(f"Concluído: {len(marcas_ids)} marcas, {total_produtos} produtos, "
          f"{total_precos} preços inseridos.")
    if ignorados:
        print("\nPreços ignorados (sem stock ou formato não reconhecido):")
        for n_linha, vinho, coluna, texto in ignorados:
            print(f"  linha {n_linha}: {vinho} [{coluna}] -> '{texto}'")


if __name__ == "__main__":
    main()
