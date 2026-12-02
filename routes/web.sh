# Web routes: sessions, CSRF protection, HTML.

Route::get / welcome::show
Route::name welcome

Route::post /users users::store
Route::name users.store

Route::get /users/{id} users::show
Route::name users.show

Route::delete /users/{id} users::destroy
Route::name users.destroy

Route::view /about about
Route::name about

Route::redirect /home /

# Laravel's health check.
Route::view /up up

# Throws, so you can admire Ignition.
Route::get /oops welcome::oops

Route::fallback abort 404
