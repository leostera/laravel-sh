# API routes, under /api: JSON in, JSON out, no CSRF.

Route::get /version api::version

Route::get /users api::users_index
Route::post /users api::users_store
Route::get /users/{id} api::users_show
Route::delete /users/{id} api::users_destroy
