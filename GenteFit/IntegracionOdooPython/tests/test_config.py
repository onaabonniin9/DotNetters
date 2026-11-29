import os
import unittest
from unittest.mock import patch

from gentefit_odoo.config import Settings

BASE = {"GENTEFIT_ODOO_URL": "http://localhost:8069/", "GENTEFIT_ODOO_API_KEY": "clave"}


class ConfigTests(unittest.TestCase):
    def _cargar(self, **extra):
        with patch.dict(os.environ, {**BASE, **extra}, clear=True):
            return Settings.from_environment()

    def test_defaults_and_trailing_slash(self):
        s = self._cargar()
        self.assertEqual(s.odoo_url, "http://localhost:8069")
        self.assertIsNone(s.database)
        self.assertEqual(s.timeout_seconds, 30)

    def test_missing_url(self):
        with patch.dict(os.environ, {"GENTEFIT_ODOO_API_KEY": "clave"}, clear=True):
            with self.assertRaisesRegex(ValueError, "GENTEFIT_ODOO_URL"):
                Settings.from_environment()

    def test_missing_api_key(self):
        with patch.dict(os.environ, {"GENTEFIT_ODOO_URL": "http://x"}, clear=True):
            with self.assertRaisesRegex(ValueError, "GENTEFIT_ODOO_API_KEY"):
                Settings.from_environment()

    def test_timeout_must_be_integer(self):
        with self.assertRaises(ValueError):
            self._cargar(GENTEFIT_ODOO_TIMEOUT_SECONDS="abc")

    def test_timeout_out_of_range(self):
        for valor in ("0", "301"):
            with self.subTest(valor=valor):
                with self.assertRaises(ValueError):
                    self._cargar(GENTEFIT_ODOO_TIMEOUT_SECONDS=valor)

    def test_database_is_optional_but_read(self):
        self.assertEqual(self._cargar(GENTEFIT_ODOO_DATABASE="bd1").database, "bd1")


if __name__ == "__main__":
    unittest.main()
