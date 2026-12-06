"""Domain errors translated to HTTP responses in main.py."""


class NotFoundError(Exception):
    def __init__(self, entity: str, entity_id: int) -> None:
        super().__init__(f"{entity} {entity_id} not found")


class ConflictError(Exception):
    pass


class BusinessRuleError(Exception):
    pass
