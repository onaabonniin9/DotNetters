import unittest
from unittest.mock import Mock

import requests

from gentefit_odoo.config import Settings
from gentefit_odoo.odoo_client import OdooApiError, OdooJson2Client


def respuesta(status=200, json_data=None, text="", json_error=False):
    r = Mock()
    r.ok = 200 <= status < 300
    r.status_code = status
    r.text = text
    r.reason = "Motivo"
    r.content = b"x" if (json_data is not None or text or json_error) else b""
    if json_error:
        r.json.side_effect = requests.JSONDecodeError("mal", "doc", 0)
    else:
        r.json.return_value = json_data
    return r


class OdooClientTests(unittest.TestCase):
    def setUp(self):
        self.client = OdooJson2Client(Settings(odoo_url="http://odoo.test", api_key="clave"))
        self.client.session = Mock()

    def _falla_con(self, **kwargs):
        self.client.session.post.return_value = respuesta(**kwargs)
        with self.assertRaises(OdooApiError) as ctx:
            self.client.call("res.partner", "search", {})
        return str(ctx.exception)

    def test_connection_error(self):
        self.client.session.post.side_effect = requests.ConnectionError("sin red")
        with self.assertRaises(OdooApiError) as ctx:
            self.client.call("res.partner", "search", {})
        self.assertIn("No se pudo conectar con Odoo", str(ctx.exception))

    def test_timeout(self):
        self.client.session.post.side_effect = requests.Timeout("tarda")
        with self.assertRaises(OdooApiError) as ctx:
            self.client.call("res.partner", "search", {})
        self.assertIn("No se pudo conectar con Odoo", str(ctx.exception))

    def test_401_unauthorized(self):
        mensaje = self._falla_con(status=401, json_data={"message": "clave mala"})
        self.assertIn("HTTP 401", mensaje)
        self.assertIn("Autenticación rechazada", mensaje)

    def test_403_forbidden(self):
        mensaje = self._falla_con(status=403, json_data={"message": "sin permiso"})
        self.assertIn("HTTP 403", mensaje)
        self.assertIn("permisos", mensaje)

    def test_404_endpoint(self):
        mensaje = self._falla_con(status=404, json_data={"message": "no existe"})
        self.assertIn("endpoint JSON-2", mensaje)

    def test_500_includes_odoo_message(self):
        mensaje = self._falla_con(status=500, json_data={"message": "fallo interno"})
        self.assertIn("HTTP 500", mensaje)
        self.assertIn("fallo interno", mensaje)

    def test_response_is_not_json(self):
        self.client.session.post.return_value = respuesta(status=200, json_error=True)
        with self.assertRaises(OdooApiError) as ctx:
            self.client.call("res.partner", "search", {})
        self.assertIn("no es JSON válido", str(ctx.exception))

    def test_connection_check_requires_a_list(self):
        self.client.session.post.return_value = respuesta(status=200, json_data={"x": 1})
        with self.assertRaises(OdooApiError):
            self.client.test_connection()

    def test_connection_check_ok(self):
        self.client.session.post.return_value = respuesta(status=200, json_data=[1])
        self.client.test_connection()

    def test_update_returning_false_is_an_error(self):
        self.client.session.post.return_value = respuesta(status=200, json_data=False)
        with self.assertRaises(OdooApiError):
            self.client.update_partner(7, {"name": "Ana"})

    def test_api_key_goes_in_the_header_only(self):
        self.assertNotIn("clave", self.client.base_url)


if __name__ == "__main__":
    unittest.main()
