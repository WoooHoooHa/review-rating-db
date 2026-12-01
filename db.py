from contextlib import contextmanager

import pymysql
from pymysql.cursors import DictCursor

from .config import DB


@contextmanager
def get_conn():
    """每個請求一條連線；區塊內沒有例外就 commit，有例外就 rollback。"""
    conn = pymysql.connect(**DB, cursorclass=DictCursor, autocommit=False)
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()
