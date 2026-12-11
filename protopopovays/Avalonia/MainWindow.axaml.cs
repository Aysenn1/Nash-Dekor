using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using MySqlConnector;

namespace NashDekor;

public partial class MainWindow : Window
{
    private static readonly IBrush Accent = Brush.Parse("#2D6033");
    private static readonly IBrush Secondary = Brush.Parse("#BBD9B2");
    private static readonly IBrush Outline = Brush.Parse("#91A38D");
    private readonly Database database = new();
    private bool busy;
    private string host = "127.0.0.1";
    private string user = "root";
    private string port = "3306";

    public MainWindow()
    {
        InitializeComponent();
        var hasGabriola = FontManager.Current.SystemFonts.Any(font => font.Name == "Gabriola");
        FontFamily = new FontFamily(hasGabriola ? "Gabriola" : "fonts:Inter#Inter");
        if (!hasGabriola)
            FontSize = 17;
        Navigation.Children.Add(Action("Продукция", ShowCatalog));
        Navigation.Children.Add(Action("Разделы", ShowSections));
        Navigation.Children.Add(Action("Расчёт материала", ShowCalculator));
        Navigation.Children.Add(Action("Отключиться", Disconnect));
        Closed += (_, _) => database.Disconnect();
        ShowConnection();
    }

    private Button Action(string label, Func<Task> command, bool primary = false)
    {
        var button = new Button { Content = label };
        button.Classes.Add("action");
        if (primary)
            button.Classes.Add("primary");
        button.Click += async (_, _) => await Run(command);
        return button;
    }

    private async Task Run(Func<Task> command)
    {
        if (busy)
            return;

        busy = true;
        Navigation.IsEnabled = false;
        Page.IsEnabled = false;
        Notice.IsVisible = false;
        try
        {
            await command();
        }
        catch (FormException error)
        {
            ShowNotice(error.Message, error: true);
        }
        catch (MySqlException error)
        {
            ShowNotice(Database.Explain(error), error: true);
        }
        finally
        {
            busy = false;
            Navigation.IsEnabled = true;
            Page.IsEnabled = true;
        }
    }

    private void StartPage(string title, Button? back = null, Button? mainAction = null)
    {
        Page.Children.Clear();
        PageScroll.Offset = new Vector(0, 0);
        Title = $"{title} · Наш декор";
        if (back is not null)
            Page.Children.Add(back);

        var heading = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto"), ColumnSpacing = 12 };
        heading.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 34,
            FontWeight = FontWeight.Bold,
            TextWrapping = TextWrapping.Wrap,
            VerticalAlignment = VerticalAlignment.Center,
        });
        if (mainAction is not null)
        {
            Grid.SetColumn(mainAction, 1);
            heading.Children.Add(mainAction);
        }
        Page.Children.Add(heading);
    }

    private void ShowNotice(string message, bool error = false)
    {
        NoticeText.Text = error ? $"⚠ Ошибка. {message}" : $"✓ {message}";
        Notice.Background = Brush.Parse(error ? "#FFF6F2" : "#EFF6ED");
        Notice.BorderBrush = error ? Brush.Parse("#A95042") : Outline;
        NoticeText.Foreground = error ? Brush.Parse("#792D24") : Accent;
        Notice.IsVisible = true;
    }

    private void ShowConnection()
    {
        Navigation.IsVisible = false;
        StartPage("Подключение к MySQL");
        var form = AddForm();
        form.Panel.Children.Add(Text("База данных: protopopovays", bold: true));
        form.Panel.Children.Add(Text("Укажите адрес сервера и данные пользователя из рабочего подключения MySQL Workbench."));
        var server = form.Text("host", "Сервер", host, maxLength: 255);
        var serverPort = form.Text("port", "Порт", port, maxLength: 5);
        var login = form.Text("user", "Пользователь", user, maxLength: 128);
        var password = form.Text("password", "Пароль", watermark: "Оставьте пустым, если пароля нет", password: true);
        form.Panel.Children.Add(Action("Подключить", async () =>
        {
            host = server.Text ?? "";
            user = login.Text ?? "";
            port = serverPort.Text ?? "";
            var catalog = await database.ConnectAsync(host, port, user, password.Text ?? "");
            password.Clear();
            RenderCatalog(catalog);
            Navigation.IsVisible = true;
        }, primary: true));
    }

    private Task Disconnect()
    {
        database.Disconnect();
        ShowConnection();
        return Task.CompletedTask;
    }

    private Editor AddForm()
    {
        var editor = new Editor();
        var border = new Border
        {
            BorderBrush = Outline,
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(5),
            Padding = new Thickness(17),
            HorizontalAlignment = HorizontalAlignment.Stretch,
            MaxWidth = 680,
            Child = editor.Panel,
        };
        Page.Children.Add(border);
        return editor;
    }

    private static TextBlock Text(string text, bool bold = false)
    {
        return new TextBlock
        {
            Text = text,
            FontWeight = bold ? FontWeight.Bold : FontWeight.Normal,
            TextWrapping = TextWrapping.Wrap,
        };
    }

    private sealed class Editor
    {
        private readonly Dictionary<string, Func<string>> fields = new();
        public StackPanel Panel { get; } = new() { Spacing = 9 };

        public TextBox Text(string name, string label, string value = "", int maxLength = 255,
                            string? watermark = null, bool password = false, bool multiline = false)
        {
            var input = new TextBox
            {
                Text = value,
                MaxLength = maxLength,
                PlaceholderText = watermark,
                AcceptsReturn = multiline,
                TextWrapping = multiline ? TextWrapping.Wrap : TextWrapping.NoWrap,
            };
            if (password)
                input.PasswordChar = '●';
            AddField(label, input);
            fields.Add(name, () => input.Text ?? "");
            return input;
        }

        public void Select(string name, string label, Choice[] options, string value = "", bool required = true)
        {
            if (!required)
                options = [new Choice("", "Не указано"), .. options];
            var input = new ComboBox
            {
                ItemsSource = options,
                SelectedItem = options.FirstOrDefault(option => option.Value == value),
                PlaceholderText = "Выберите значение",
                HorizontalAlignment = HorizontalAlignment.Stretch,
            };
            AddField(label, input);
            if (required && options.Length == 0)
                Panel.Children.Add(MainWindow.Text("Сначала добавьте запись в связанном разделе."));
            fields.Add(name, () => (input.SelectedItem as Choice)?.Value ?? "");
        }

        private void AddField(string label, Control control)
        {
            AutomationProperties.SetName(control, label);
            Panel.Children.Add(new StackPanel { Spacing = 2, Children = { MainWindow.Text(label), control } });
        }

        public Dictionary<string, string> Values()
        {
            return fields.ToDictionary(field => field.Key, field => field.Value());
        }
    }
}
