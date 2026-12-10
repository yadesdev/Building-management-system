#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when the first Flutter frame is received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  GtkWidget* window = gtk_widget_get_toplevel(GTK_WIDGET(view));
  gtk_widget_show(window);
  gtk_window_present(GTK_WINDOW(window));
}

static gboolean is_spreadsheet_file(const GtkFileFilterInfo* info,
                                    gpointer user_data) {
  if (info->display_name == nullptr) return FALSE;
  g_autofree gchar* filename = g_ascii_strdown(info->display_name, -1);
  return g_str_has_suffix(filename, ".xlsx") ||
         g_str_has_suffix(filename, ".csv");
}

static void export_file_method_cb(FlMethodChannel* channel,
                                  FlMethodCall* call,
                                  gpointer user_data) {
  const char* method = fl_method_call_get_name(call);
  const bool saving = g_strcmp0(method, "selectSavePath") == 0;
  if (!saving && g_strcmp0(method, "selectSpreadsheet") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }

  FlValue* args = fl_method_call_get_args(call);
  auto string_arg = [args](const char* key) -> const char* {
    if (fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return nullptr;
    FlValue* value = fl_value_lookup_string(args, key);
    return value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_STRING
               ? fl_value_get_string(value)
               : nullptr;
  };
  const char* title = string_arg("title");
  const char* filename = string_arg("filename");
  const char* cancel = string_arg("cancel");
  const char* accept = string_arg("accept");
  if (title == nullptr || cancel == nullptr || accept == nullptr ||
      (saving && filename == nullptr)) {
    fl_method_call_respond_error(call, "invalid-arguments",
                                 "Missing save dialog options", nullptr, nullptr);
    return;
  }

  GtkWidget* dialog = gtk_file_chooser_dialog_new(
      title, GTK_WINDOW(user_data),
      saving ? GTK_FILE_CHOOSER_ACTION_SAVE : GTK_FILE_CHOOSER_ACTION_OPEN,
      cancel, GTK_RESPONSE_CANCEL, accept, GTK_RESPONSE_ACCEPT, nullptr);
  gtk_window_set_destroy_with_parent(GTK_WINDOW(dialog), TRUE);
  GtkFileChooser* chooser = GTK_FILE_CHOOSER(dialog);
  if (saving) {
    gtk_file_chooser_set_current_name(chooser, filename);
    gtk_file_chooser_set_do_overwrite_confirmation(chooser, TRUE);
  } else {
    GtkFileFilter* spreadsheets = gtk_file_filter_new();
    gtk_file_filter_set_name(spreadsheets, "Excel (.xlsx), CSV (.csv)");
    gtk_file_filter_add_custom(spreadsheets, GTK_FILE_FILTER_DISPLAY_NAME,
                               is_spreadsheet_file, nullptr, nullptr);
    gtk_file_chooser_add_filter(chooser, spreadsheets);
  }
  gtk_dialog_set_default_response(GTK_DIALOG(dialog), GTK_RESPONSE_ACCEPT);

  g_autofree gchar* path = nullptr;
  if (gtk_dialog_run(GTK_DIALOG(dialog)) == GTK_RESPONSE_ACCEPT) {
    path = gtk_file_chooser_get_filename(chooser);
  }
  gtk_widget_destroy(dialog);

  g_autoptr(FlValue) result =
      path == nullptr ? fl_value_new_null() : fl_value_new_string(path);
  fl_method_call_respond_success(call, result, nullptr);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "BMS - Building Manager");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "BMS - Building Manager");
  }

  gtk_window_set_default_size(window, 1280, 720);

  g_autoptr(GtkCssProvider) startup_style = gtk_css_provider_new();
  gtk_css_provider_load_from_data(
      startup_style, "window { background-color: #173e35; }", -1, nullptr);
  gtk_style_context_add_provider(
      gtk_widget_get_style_context(GTK_WIDGET(window)),
      GTK_STYLE_PROVIDER(startup_style), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Match Flutter's startup screen before the first frame is painted.
  gdk_rgba_parse(&background_color, "#173e35");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  gtk_widget_show(GTK_WIDGET(window));
  gtk_window_present(window);

  // Reveal the Flutter view when it renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) export_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "bms_et/export_file", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      export_channel, export_file_method_cb, window, nullptr);
  g_object_set_data_full(G_OBJECT(view), "bms-export-channel",
                         g_steal_pointer(&export_channel), g_object_unref);


  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
