// 1.00: the infected's per-step maths in native code (horde.cpp). Registered as the class HordeNative; GDScript finds
// it with ClassDB.class_exists("HordeNative") (1.01: and GoreNative, gore.cpp) and keeps its own way when it is
// not there (the Android APK).
#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

#include "gore.h"
#include "horde.h"

using namespace godot;

static void initialize_horde(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(HordeNative);
	// 1.01: blood's drops (gore.cpp).
	GDREGISTER_CLASS(GoreNative);
}

static void uninitialize_horde(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
}

extern "C" {
GDExtensionBool GDE_EXPORT horde_library_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_horde);
	init_obj.register_terminator(uninitialize_horde);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
