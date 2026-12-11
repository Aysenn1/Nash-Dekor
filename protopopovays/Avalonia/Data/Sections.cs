namespace NashDekor;

internal sealed record SectionField(
    string Name, string Label, string Kind = "text",
    bool Required = true, int Length = 255, FieldReference? Reference = null,
    Choice[]? Options = null, int IntegerPlaces = 10, int DecimalPlaces = 2);

internal sealed record FieldReference(string Table, string Column, string? Role = null);

internal sealed record SectionDefinition(
    string Title, string Group, SectionField[] Fields, string Mode = "edit");

internal static class Sections
{
    public static IReadOnlyDictionary<string, SectionDefinition> All { get; } =
        new Dictionary<string, SectionDefinition>
        {
            ["partners"] = new("Партнёры", "Партнёры и продажи",
            [
                new("name", "Наименование", Length: 200),
                new("partner_type", "Тип партнёра", Length: 60),
                new("tax_number", "ИНН", "tax_number", Length: 12),
                new("legal_address", "Юридический адрес"),
                new("director", "ФИО директора", Length: 150),
                new("phone", "Телефон", Required: false, Length: 32),
                new("email", "Электронная почта", "email", Required: false, Length: 254),
                new("logo_path", "Файл логотипа", Required: false),
                new("rating", "Рейтинг", "int"),
            ]),
            ["buyers"] = new("Покупатели", "Партнёры и продажи",
            [
                new("name", "Имя или наименование", Length: 200),
                new("partner_id", "Партнёр", "select", Reference: new("partners", "name")),
                new("phone", "Телефон", Required: false, Length: 32),
                new("email", "Электронная почта", "email", Required: false, Length: 254),
            ]),
            ["sales_points"] = new("Места продаж", "Партнёры и продажи",
            [
                new("name", "Наименование", Length: 200),
                new("partner_id", "Партнёр", "select", Reference: new("partners", "name")),
                new("channel", "Канал продаж", Length: 60),
                new("address", "Адрес или сайт", Required: false),
            ]),
            ["partner_sales"] = new("Продажи партнёров", "Партнёры и продажи",
            [
                new("sales_point_id", "Место продаж", "select", Reference: new("sales_points", "name")),
                new("product_id", "Продукт", "select", Reference: new("products", "name")),
                new("sold_on", "Дата продажи", "date"),
                new("quantity", "Количество", "positive_int"),
                new("unit_price", "Цена за единицу, ₽", "decimal"),
            ]),
            ["partner_rating_history"] = new("История рейтинга", "Партнёры и продажи",
            [
                new("partner_id", "Партнёр", "select", Reference: new("partners", "name")),
                new("previous_rating", "Прежний рейтинг"),
                new("new_rating", "Новый рейтинг"),
                new("changed_at", "Когда изменено", "datetime-local"),
            ], "read"),
            ["orders"] = new("Заявки", "Заявки",
            [
                new("order_number", "Номер заявки", Length: 30),
                new("partner_id", "Партнёр", "select", Reference: new("partners", "name")),
                new("status", "Статус", "select", Options:
                [
                    new("draft", "Согласование"),
                    new("awaiting_deposit", "Ожидает предоплаты"),
                    new("production", "В производстве"),
                    new("ready", "Готова"),
                    new("completed", "Выполнена"),
                    new("cancelled", "Отменена"),
                ]),
                new("manager_id", "Менеджер", "select", Reference: new("employees", "name", "manager")),
                new("created_on", "Дата создания", "date"),
                new("deposit_paid_on", "Дата предоплаты", "date", Required: false),
                new("paid_on", "Дата полной оплаты", "date", Required: false),
                new("delivery_method", "Способ получения", "select", Required: false, Options:
                [
                    new("delivery", "Доставка"),
                    new("pickup", "Самовывоз"),
                ]),
            ]),
            ["order_items"] = new("Позиции заявок", "Заявки",
            [
                new("order_id", "Номер заявки", "select", Reference: new("orders", "order_number")),
                new("product_id", "Продукт", "select", Reference: new("products", "name")),
                new("quantity", "Количество", "positive_int"),
                new("unit_price", "Цена за единицу, ₽", "decimal"),
                new("production_date", "Дата изготовления", "date"),
            ]),
            ["suppliers"] = new("Поставщики", "Поставки и склад",
            [
                new("name", "Наименование", Length: 200),
                new("supplier_type", "Тип поставщика", Length: 60),
                new("tax_number", "ИНН", "tax_number", Length: 12),
                new("phone", "Телефон", Required: false, Length: 32),
                new("email", "Электронная почта", "email", Required: false, Length: 254),
            ]),
            ["material_suppliers"] = new("Материалы поставщиков", "Поставки и склад",
            [
                new("supplier_id", "Поставщик", "select", Reference: new("suppliers", "name")),
                new("material_id", "Материал", "select", Reference: new("materials", "name")),
            ]),
            ["material_movements"] = new("Движение материалов", "Поставки и склад",
            [
                new("material_id", "Материал", "select", Reference: new("materials", "name")),
                new("movement_type", "Операция", "select", Options:
                [
                    new("receipt", "Поступление"),
                    new("reserve", "Резерв"),
                    new("release", "Снятие резерва"),
                    new("issue", "Отпуск из резерва"),
                    new("writeoff", "Списание"),
                ]),
                new("quantity", "Количество", "positive_decimal", IntegerPlaces: 8, DecimalPlaces: 4),
                new("supplier_id", "Поставщик при поступлении", "select", Required: false, Reference: new("suppliers", "name")),
                new("batch_id", "Партия производства", "select", Required: false, Reference: new("production_batches", "batch_number")),
                new("movement_on", "Дата операции", "date"),
                new("quality_note", "Качество поставки / примечание", Required: false),
            ], "append"),
            ["material_inventory"] = new("Остатки материалов", "Поставки и склад",
            [
                new("name", "Материал"),
                new("unit_name", "Ед. изм."),
                new("on_hand", "На складе"),
                new("reserved", "В резерве"),
                new("available", "Доступно"),
            ], "read"),
            ["product_movements"] = new("Движение готовой продукции", "Поставки и склад",
            [
                new("product_id", "Продукт", "select", Reference: new("products", "name")),
                new("movement_type", "Операция", "select", Options:
                [
                    new("receipt", "Поступление"),
                    new("shipment", "Выбытие"),
                ]),
                new("quantity", "Количество", "positive_int"),
                new("movement_on", "Дата операции", "date"),
            ], "append"),
            ["product_inventory"] = new("Остатки готовой продукции", "Поставки и склад",
            [
                new("name", "Продукт"),
                new("on_hand", "На складе"),
            ], "read"),
            ["material_details"] = new("Описание материалов", "Поставки и склад",
            [
                new("material_id", "Материал", "select", Reference: new("materials", "name")),
                new("description", "Описание", "textarea", Required: false, Length: 4000),
                new("image_path", "Файл изображения", Required: false),
            ]),
            ["production_batches"] = new("Производственные партии", "Производство",
            [
                new("batch_number", "Номер партии", Length: 30),
                new("product_id", "Продукт", "select", Reference: new("products", "name")),
                new("quantity", "Количество", "positive_int"),
                new("foreman_id", "Мастер", "select", Reference: new("employees", "name", "foreman")),
                new("workshop_number", "Номер цеха", "positive_int"),
                new("planned_on", "Плановая дата", "date"),
                new("completed_on", "Дата завершения", "date", Required: false),
                new("quality_status", "Контроль качества", "select", Options:
                [
                    new("waiting", "Ожидает проверки"),
                    new("accepted", "Принято"),
                    new("rejected", "Брак"),
                ]),
            ]),
            ["product_details"] = new("Характеристики продукции", "Производство",
            [
                new("product_id", "Продукт", "select", Reference: new("products", "name")),
                new("description", "Описание", "textarea", Required: false, Length: 4000),
                new("image_path", "Файл изображения", Required: false),
                new("certificate_path", "Файл сертификата", Required: false),
                new("standard_number", "Номер стандарта", Required: false, Length: 60),
                new("package_length", "Длина упаковки, м", "positive_decimal", Required: false, IntegerPlaces: 6, DecimalPlaces: 2),
                new("package_width", "Ширина упаковки, м", "positive_decimal", Required: false, IntegerPlaces: 6, DecimalPlaces: 2),
                new("package_height", "Высота упаковки, м", "positive_decimal", Required: false, IntegerPlaces: 6, DecimalPlaces: 2),
                new("net_weight", "Масса без упаковки, кг", "positive_decimal", Required: false, IntegerPlaces: 6, DecimalPlaces: 2),
                new("gross_weight", "Масса с упаковкой, кг", "positive_decimal", Required: false, IntegerPlaces: 6, DecimalPlaces: 2),
                new("production_minutes", "Время изготовления, мин", "positive_int", Required: false),
                new("workshop_number", "Номер цеха", "positive_int", Required: false),
                new("workers_required", "Число работников", "positive_int", Required: false),
            ]),
            ["product_price_history"] = new("История цен продукции", "Производство",
            [
                new("product_id", "Продукт", "select", Reference: new("products", "name")),
                new("previous_price", "Прежняя цена, ₽"),
                new("new_price", "Новая цена, ₽"),
                new("changed_at", "Когда изменено", "datetime-local"),
            ], "read"),
            ["employees"] = new("Сотрудники", "Сотрудники и доступ",
            [
                new("name", "ФИО", Length: 150),
                new("job_role", "Роль", "select", Options:
                [
                    new("manager", "Менеджер"),
                    new("foreman", "Мастер"),
                    new("worker", "Работник"),
                    new("analyst", "Аналитик"),
                    new("hr", "Кадровик"),
                ]),
                new("access_card", "Номер пропуска", Required: false, Length: 50),
                new("birth_date", "Дата рождения", "date", Required: false),
                new("passport_details", "Паспортные данные", Required: false, Length: 100),
                new("bank_details", "Банковские реквизиты", Required: false),
                new("has_family", "Наличие семьи", "select", Required: false, Options:
                [
                    new("1", "Да"),
                    new("0", "Нет"),
                ]),
                new("health_note", "Сведения о здоровье", Required: false),
            ]),
            ["equipment"] = new("Оборудование", "Сотрудники и доступ",
            [
                new("name", "Наименование", Length: 150),
                new("inventory_number", "Инвентарный номер", Length: 40),
                new("workshop_number", "Номер цеха", "positive_int"),
            ]),
            ["equipment_permissions"] = new("Допуски к оборудованию", "Сотрудники и доступ",
            [
                new("employee_id", "Сотрудник", "select", Reference: new("employees", "name")),
                new("equipment_id", "Оборудование", "select", Reference: new("equipment", "name")),
                new("approved_on", "Дата выдачи", "date"),
                new("expires_on", "Действует до", "date", Required: false),
            ]),
            ["access_events"] = new("Журнал проходов", "Сотрудники и доступ",
            [
                new("employee_id", "Сотрудник", "select", Reference: new("employees", "name")),
                new("checkpoint", "Точка прохода", Length: 100),
                new("direction", "Направление", "select", Options:
                [
                    new("entry", "Вход"),
                    new("exit", "Выход"),
                ]),
                new("recorded_at", "Время", "datetime-local"),
            ], "append"),
        };
}
